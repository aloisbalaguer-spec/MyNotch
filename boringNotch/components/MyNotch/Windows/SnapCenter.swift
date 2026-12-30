//
//  SnapCenter.swift
//  MyNotch
//
//  Une fenêtre amenée vers l'encoche : choisir une zone, la placer, puis remplir les zones libres.
//

import AppKit
import Combine
import Defaults
import SwiftUI

/// Reconnaît une fenêtre déplacée à la main, sans jamais lire ce qu'elle contient.
struct SnapDrag: Equatable {
    let window: SnapWindow

    /// Redimensionner par le haut garde le bas en place ; déplacer, non. Une fenêtre déjà rangée par
    /// macOS reprend sa taille quand on l'attrape : la taille seule ne suffit donc pas.
    func isMoving(to bounds: CGRect) -> Bool {
        let start = window.bounds
        let keepsSize = abs(start.width - bounds.width) < 1 && abs(start.height - bounds.height) < 1
        return keepsSize ? hypot(start.minX - bounds.minX, start.minY - bounds.minY) > 2 : abs(start.maxY - bounds.maxY) > 2
    }
}

@MainActor
@Observable
final class SnapCenter {
    static let shared = SnapCenter()

    enum Step: Equatable {
        case choose(SnapTarget?)
        case fill(SnapLayout, zone: Int, windows: [SnapWindow])
        /// L'autorisation d'Accessibilité manque.
        case explain
    }

    private(set) var step: Step?
    private var hostID: ObjectIdentifier?

    /// La souris est sur les propositions : elles restent.
    @ObservationIgnored var isHovered = false
    @ObservationIgnored private weak var host: BoringViewModel?
    @ObservationIgnored private var screen: NSScreen?
    @ObservationIgnored private var hostForScreen: (NSScreen) -> BoringViewModel? = { _ in nil }
    @ObservationIgnored private var press: CGPoint?
    @ObservationIgnored private var drag: SnapDrag?
    @ObservationIgnored private var freeZones: [Int] = []
    @ObservationIgnored private var placed: Set<CGWindowID> = []
    @ObservationIgnored private var isAuthorized = false
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var subscriptions: Set<AnyCancellable> = []
    @ObservationIgnored private var timeout: Task<Void, Never>?
    @ObservationIgnored private let preview = SnapPreview()

    private static let patience: Duration = .seconds(8)
    private static let suggestionCount = 5

    func isShowing(_ vm: BoringViewModel) -> Bool { step != nil && hostID == ObjectIdentifier(vm) }

    // MARK: Écouter la souris

    func start(host: @escaping (NSScreen) -> BoringViewModel?) {
        hostForScreen = host
        Defaults.publisher(.snapWindows).receive(on: DispatchQueue.main).sink { [weak self] change in
            MainActor.assumeIsolated { change.newValue ? self?.watch() : self?.unwatch() }
        }
        .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged).receive(on: DispatchQueue.main)
            .sink { [weak self] note in
                guard let granted = note.userInfo?["granted"] as? Bool else { return }
                MainActor.assumeIsolated { self?.isAuthorized = granted }
            }
            .store(in: &subscriptions)
    }

    private func watch() {
        guard monitor == nil else { return }
        Task { isAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized() }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            MainActor.assumeIsolated {
                switch event.type {
                case .leftMouseDown: self?.pressed(NSEvent.mouseLocation)
                case .leftMouseDragged: self?.dragged(NSEvent.mouseLocation)
                default: self?.released()
                }
            }
        }
    }

    private func unwatch() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        press = nil
        drag = nil
        end()
    }

    private func pressed(_ point: CGPoint) {
        // Un clic dans une autre app répond « Rien ».
        end()
        press = point
        drag = nil
    }

    private func dragged(_ point: CGPoint) {
        guard let press else { return }
        guard let drag else {
            // Ni une fenêtre ni un titre sous le premier clic : ce glisser ne nous regarde pas.
            guard let window = SnapWindows.window(at: SnapWindows.flipped(press)) else { return self.press = nil }
            self.drag = SnapDrag(window: window)
            return
        }
        if case .choose = step { return choose(at: point) }
        guard step == nil, let screen = Self.screen(at: point),
            let host = hostForScreen(screen), !host.isShowingWelcome,
            Self.approach(of: host.closedNotchSize, on: screen.frame).contains(point),
            let bounds = SnapWindows.window(drag.window.id)?.bounds, drag.isMoving(to: bounds)
        else { return }
        begin(on: screen, host: host)
    }

    private func released() {
        defer { press = nil }
        guard case .choose(let target) = step else { return }
        guard let target, let window = drag?.window, let screen else { return end() }
        Task { await drop(window, on: target, screen: screen) }
    }

    /// Tout en haut, le curseur est sur le bord même de l'écran, que `contains` exclut.
    private static func screen(at point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(CGPoint(x: point.x, y: point.y - 1)) }
    }

    /// Autour de l'encoche fermée : le curseur y arrive quand la fenêtre touche déjà le haut de l'écran.
    static func approach(of closed: CGSize, on screen: CGRect) -> CGRect {
        let width = closed.width + 160, height = max(closed.height, 24) + 14
        return CGRect(x: screen.midX - width / 2, y: screen.maxY - height, width: width, height: height + 1)
    }

    // MARK: Choisir

    private func begin(on screen: NSScreen, host: BoringViewModel) {
        guard isAuthorized else { return explain(on: screen, host: host) }
        placed = []
        show(.choose(nil), on: screen, host: host)
    }

    private func explain(on screen: NSScreen, host: BoringViewModel) {
        press = nil
        Task {
            isAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
            guard !isAuthorized, !Defaults[.snapExplained] else { return }
            Defaults[.snapExplained] = true
            show(.explain, on: screen, host: host)
            wait()
        }
    }

    func show(_ step: Step, on screen: NSScreen, host: BoringViewModel) {
        self.screen = screen
        self.host = host
        withAnimation(NotchTheme.openAnimation) {
            hostID = ObjectIdentifier(host)
            self.step = step
            host.isSnapping = true
            if host.notchState == .closed { host.open() }
        }
    }

    private func choose(at point: CGPoint) {
        guard let host, let screen else { return end() }
        let size = host.notchSize
        let panel = CGRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height + 1)
        guard panel.insetBy(dx: -24, dy: -24).contains(point) else { return end() }
        let inside = CGPoint(x: point.x - panel.minX - cornerRadiusInsets.opened.top, y: screen.frame.maxY - point.y)
        let target = Self.palette(for: host).target(at: inside)
        guard step != .choose(target) else { return }
        step = .choose(target)
        showPreview(target)
    }

    static func palette(for host: BoringViewModel) -> SnapPalette {
        SnapPalette(
            width: host.notchSize.width - 2 * cornerRadiusInsets.opened.top,
            headerHeight: NotchMetrics.headerHeight(closedHeight: host.closedNotchSize.height),
            scale: Defaults[.panelSize].scale)
    }

    private func showPreview(_ target: SnapTarget?) {
        guard let target, let screen else { return preview.hide() }
        preview.show(SnapWindows.flipped(Self.frame(target, on: screen)), on: screen)
    }

    /// En coordonnées de fenêtres, dans la partie libre de l'écran (sans la barre des menus ni le Dock).
    static func frame(_ target: SnapTarget, on screen: NSScreen) -> CGRect {
        target.layout.frame(
            of: target.zone, in: SnapWindows.flipped(screen.visibleFrame), gap: CGFloat(Defaults[.snapGap]))
    }

    // MARK: Placer

    private func drop(_ window: SnapWindow, on target: SnapTarget, screen: NSScreen) async {
        guard await place(window, on: target, screen: screen, raises: false) else {
            end()
            return NoticeCenter.shared.line(
                "fenetre", icon: "macwindow", title: window.app, detail: .text(String(localized: "This window cannot be moved")))
        }
        placed = [window.id]
        freeZones = target.layout.zones.indices.filter { $0 != target.zone }
        await proposeNext(target.layout)
    }

    private func place(_ window: SnapWindow, on target: SnapTarget, screen: NSScreen, raises: Bool) async -> Bool {
        let wanted = Self.frame(target, on: screen), area = SnapWindows.flipped(screen.visibleFrame)
        guard let placed = await fit(window, to: wanted, in: area, raises: raises) else { return false }
        // Lâchée en haut de l'écran, une fenêtre est aussi rangée par macOS : on repasse après lui.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard let now = SnapWindows.window(window.id)?.bounds, !Self.isNear(now, placed), press == nil else { return }
            _ = await fit(window, to: wanted, in: area, raises: false)
        }
        return true
    }

    /// Une fenêtre qui refuse d'être si petite reste entière à l'écran.
    private func fit(_ window: SnapWindow, to wanted: CGRect, in area: CGRect, raises: Bool) async -> CGRect? {
        let helper = XPCHelperClient.shared
        guard let result = await helper.placeWindow(window.id, of: window.pid, in: wanted, raises: raises) else { return nil }
        let origin = Self.origin(of: result.size, wanted: wanted, in: area)
        guard origin != wanted.origin else { return result }
        return await helper.placeWindow(window.id, of: window.pid, in: CGRect(origin: origin, size: result.size), raises: false) ?? result
    }

    static func origin(of size: CGSize, wanted: CGRect, in area: CGRect) -> CGPoint {
        CGPoint(
            x: size.width > wanted.width + 1 ? max(area.minX, min(wanted.minX, area.maxX - size.width)) : wanted.minX,
            y: size.height > wanted.height + 1 ? max(area.minY, min(wanted.minY, area.maxY - size.height)) : wanted.minY)
    }

    private static func isNear(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 3 && abs(a.minY - b.minY) < 3 && abs(a.width - b.width) < 3 && abs(a.height - b.height) < 3
    }

    // MARK: Remplir les zones libres

    private func proposeNext(_ layout: SnapLayout) async {
        guard Defaults[.snapSuggests], let screen, let host, let zone = freeZones.first else { return end() }
        let windows = await titled(Array(SnapWindows.others(on: screen, except: placed).prefix(Self.suggestionCount)))
        guard !windows.isEmpty else { return end() }
        show(.fill(layout, zone: zone, windows: windows), on: screen, host: host)
        showPreview(SnapTarget(layout: layout, zone: zone))
        wait()
    }

    /// Deux fenêtres de la même app se distinguent par leur titre.
    private func titled(_ windows: [SnapWindow]) async -> [SnapWindow] {
        var result: [SnapWindow] = []
        for window in windows {
            var copy = window
            if windows.filter({ $0.pid == window.pid }).count > 1 {
                copy.title = await XPCHelperClient.shared.windowTitle(window.id, of: window.pid)
            }
            result.append(copy)
        }
        return result
    }

    func fill(with window: SnapWindow) {
        guard case .fill(let layout, let zone, _) = step, let screen else { return }
        timeout?.cancel()
        freeZones.removeAll { $0 == zone }
        placed.insert(window.id)
        Task {
            guard await place(window, on: SnapTarget(layout: layout, zone: zone), screen: screen, raises: true) else {
                // Refusée : la zone reste libre, les autres fenêtres sont proposées.
                freeZones.insert(zone, at: 0)
                return await proposeNext(layout)
            }
            await proposeNext(layout)
        }
    }

    func requestAuthorization() {
        XPCHelperClient.shared.requestAccessibilityAuthorization()
        end()
    }

    private func wait() {
        timeout?.cancel()
        timeout = Task { [weak self] in
            repeat { try? await Task.sleep(for: Self.patience) } while !Task.isCancelled && self?.isHovered == true
            if !Task.isCancelled { self?.end() }
        }
    }

    // MARK: Finir

    func end() {
        guard step != nil else { return }
        let host = host
        hostClosed()
        withAnimation(NotchTheme.openAnimation) { host?.close() }
    }

    /// L'encoche se ferme, par nous ou autrement.
    func hostClosed() {
        guard step != nil else { return }
        timeout?.cancel()
        preview.hide()
        step = nil
        hostID = nil
        isHovered = false
        host?.isSnapping = false
        host = nil
        screen = nil
    }
}
