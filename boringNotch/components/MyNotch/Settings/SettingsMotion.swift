//
//  SettingsMotion.swift
//  MyNotch
//
//  Le mouvement des réglages : tuiles qui s'ouvrent, en-tête qui se réduit, défilement amorti.
//

import AppKit
import Defaults
import SwiftUI

/// Les pages : une par tuile de l'accueil, et une par onglet.
enum SettingsPage: Hashable, Identifiable {
    case style, tabBar, closed, header, alerts, windows, gestures, profiles, general, updates
    case module(NotchViews)

    static let modules: [NotchViews] = [.music, .weather, .timer, .calendar, .bluetooth, .mac, .shelf, .apps, .notes, .clipboard]
        + (MoneyApp.isInstalled ? [.finance] : [])
    static let allCases: [SettingsPage] =
        [.style] + modules.map(SettingsPage.module) + [.closed, .alerts, .tabBar, .windows, .header, .gestures, .profiles, .general, .updates]

    /// Le chrono séparé se règle avec le minuteur.
    static func page(for module: NotchViews) -> SettingsPage { .module(module == .stopwatch ? .timer : module) }

    var id: String {
        if case .module(let module) = self { return module.rawValue }
        return String(describing: self)
    }

    var label: LocalizedStringKey {
        switch self {
        case .style: return "Style"
        case .tabBar: return "Tab bar"
        case .closed: return "Closed notch"
        case .header: return "Battery and buttons"
        case .alerts: return "Alerts"
        case .windows: return "Windows"
        case .gestures: return "Gestures"
        case .profiles: return "Profiles"
        case .general: return "General"
        case .updates: return "Software updates"
        case .module(let module): return module.label
        }
    }

    var icon: String {
        switch self {
        case .style: return "paintbrush.fill"
        case .tabBar: return "dock.rectangle"
        case .closed: return "rectangle.topthird.inset.filled"
        case .header: return "battery.75percent"
        case .alerts: return "bell.fill"
        case .windows: return "rectangle.split.2x1.fill"
        case .gestures: return "hand.draw.fill"
        case .profiles: return "person.fill"
        case .general: return "gearshape.fill"
        case .updates: return "arrow.down.circle.fill"
        case .module(let module): return module.icon
        }
    }
}

enum ScrollSoftness: String, CaseIterable, Identifiable, Defaults.Serializable {
    case natural, damped, magnetic

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .natural: return "Natural"
        case .damped: return "Damped"
        case .magnetic: return "Magnetic"
        }
    }
}

extension Defaults.Keys {
    static let settingsSoftness = Key<ScrollSoftness>("settingsSoftness", default: .damped)
    static let settingsEdgeFade = Key<Bool>("settingsEdgeFade", default: true)
    static let settingsRowAppear = Key<Bool>("settingsRowAppear", default: true)
    static let settingsPreviewShrink = Key<Bool>("settingsPreviewShrink", default: true)
    static let swipeBetweenSettings = Key<Bool>("swipeBetweenSettings", default: true)
}

/// Ce que l'en-tête lit pendant un défilement : à part, pour ne redessiner que lui.
@MainActor
@Observable
final class PageScroll {
    var offset: CGFloat = 0
    var contentHeight: CGFloat = 0
    var viewportHeight: CGFloat = 0
    @ObservationIgnored let scroller = SoftScroller()

    var remaining: CGFloat { max(0, contentHeight - viewportHeight - offset) }
}

/// L'accueil et la page ouverte. Une tuile s'agrandit pour devenir sa page, et la page y retourne.
@MainActor
@Observable
final class SettingsMotion {
    /// Dernière page ouverte ; gardée prête sous l'accueil.
    private(set) var page: SettingsPage = .style
    private(set) var isOpen = false
    /// 0 : la page a la taille de sa tuile ; 1 : elle remplit la fenêtre.
    private(set) var reveal: CGFloat = 0
    /// « Plus d'options » déplié.
    var isExpanded = false
    var isSearching = false
    /// Ligne trouvée par la recherche, le temps d'y aller et de la montrer.
    private(set) var target: LocalizedStringKey?
    /// Change à chaque recherche : la même ligne peut être demandée deux fois de suite.
    private(set) var targetTurn = 0
    /// La ligne demandée existe bien dans la page.
    @ObservationIgnored private(set) var isTargetFound = false

    let scroll = PageScroll()
    @ObservationIgnored private var dragged: CGFloat = 0
    @ObservationIgnored private var arrival: Task<Void, Never>?

    private static let animation = Animation.timingCurve(0.22, 0.8, 0.24, 1, duration: 0.5)
    /// Course des doigts qui referme entièrement la page.
    private static let dragLength: CGFloat = 420

    private var animation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Self.animation
    }

    // MARK: Ouvrir et fermer

    func open(_ page: SettingsPage, row: LocalizedStringKey? = nil, isExpanded: Bool = false) {
        isSearching = false
        arrival?.cancel()
        scroll.scroller.jump(to: 0)
        if isOpen {
            withAnimation(animation) { set(page, row, isExpanded) }
        } else {
            set(page, row, isExpanded)
            isOpen = true
        }
        // La page est construite dans une image, puis le mouvement commence : il ne saute pas.
        Task {
            try? await Task.sleep(for: .milliseconds(20))
            if isOpen { withAnimation(animation) { reveal = 1 } }
        }
    }

    private func set(_ page: SettingsPage, _ row: LocalizedStringKey?, _ isExpanded: Bool) {
        self.page = page
        self.isExpanded = isExpanded
        target = row
        targetTurn += 1
        isTargetFound = false
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        target = nil
        withAnimation(animation) { reveal = 0 }
    }

    /// Deux doigts vers la droite : la page suit et retourne vers sa tuile.
    func drag(by delta: CGFloat) {
        guard isOpen else { return }
        dragged = max(0, dragged + delta)
        reveal = 1 - min(1, dragged / Self.dragLength)
    }

    func endDrag() {
        guard dragged > 0 else { return }
        let isFar = dragged > Self.dragLength * 0.25
        dragged = 0
        if isFar { close() } else { withAnimation(animation) { reveal = 1 } }
    }

    // MARK: Aller à une ligne

    /// La ligne cherchée a une place ; elle peut encore bouger pendant que la page se déplie.
    /// La ligne précédente, qui s'efface encore, ne compte plus.
    func targetMoved(to y: CGFloat, header: CGFloat, turn: Int) {
        guard turn == targetTurn else { return }
        isTargetFound = true
        arrival?.cancel()
        arrival = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            let goal = y - header - (scroll.viewportHeight - header) * 0.4
            scroll.scroller.glide(to: goal, duration: animation == nil ? 0 : 0.6) {}
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.5)) { target = nil }
        }
    }
}

/// Tailles de l'aperçu en haut d'une page : grand au repos, réduit quand on défile.
struct PreviewMetrics: Equatable {
    /// Encoche ouverte, avec la barre posée dessous.
    var open = CGSize.zero
    var window = CGSize.zero

    private static let compactHeight: CGFloat = 176
    /// Feux de la fenêtre et bouton de retour, à gauche ; autant à droite pour rester centré.
    private var buttonSpace: CGFloat { SettingsScale.isNarrow(window) ? 124 : 84 + 102 * scale }
    private var scale: CGFloat { SettingsScale.value(for: window) }
    private static let noticeWidth: CGFloat = 440
    private static let closedWidth: CGFloat = 340

    /// Dans une petite fenêtre, l'aperçu laisse la place aux boutons et aux réglages.
    var fullScale: CGFloat {
        guard open.height > 0 else { return 0.84 }
        return min(0.84 * scale, max(0.45, min(window.height * 0.42 / open.height, fitting(open.width))))
    }

    private func fitting(_ width: CGFloat) -> CGFloat { (window.width - 2 * buttonSpace) / width }

    func height(_ page: SettingsPage) -> CGFloat {
        switch page.previewShape {
        case .open: return open.height * fullScale + 20
        case .closed, .notice: return Self.compactHeight * scale
        // La place des boutons du haut.
        case .none: return 46 * scale
        }
    }

    func shrinkRange(_ page: SettingsPage) -> CGFloat {
        page.previewShape == .open ? open.height * fullScale / 2 + 6 : 0
    }

    func stage(_ page: SettingsPage, offset: CGFloat, shrinks: Bool) -> (height: CGFloat, scale: CGFloat) {
        let range = shrinkRange(page)
        let used = shrinks ? min(max(offset, 0), range) : 0
        switch page.previewShape {
        case .open: return (height(page) - used, fullScale * (1 - 0.5 * used / range))
        case .closed: return (height(page), min(1.6 * scale, fitting(Self.closedWidth)))
        case .none: return (height(page), fullScale)
        case .notice: return (height(page), min(1.25 * scale, max(0.8, fitting(Self.noticeWidth))))
        }
    }
}

extension SettingsPage {
    enum PreviewShape { case open, closed, notice, none }

    var previewShape: PreviewShape {
        switch self {
        case .closed: return .closed
        case .alerts: return .notice
        case .updates: return .none
        default: return .open
        }
    }
}

// MARK: - Défilement amorti

/// Pilote un défilement vertical natif : la page rejoint le doigt en douceur et s'arrête sans rebond.
@MainActor
final class SoftScroller: NSObject {
    weak var scrollView: NSScrollView?

    private enum Motion {
        case follow
        case glide(from: CGFloat, duration: CFTimeInterval)
    }

    private var elapsed: CFTimeInterval = 0

    private static let longestStep: CFTimeInterval = 1.0 / 45
    private static let smoothing: CFTimeInterval = 0.095
    private var motion = Motion.follow
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var position: CGFloat = 0
    private var target: CGFloat = 0
    private var completion: (() -> Void)?

    private var current: CGFloat {
        scrollView?.contentView.bounds.minY ?? 0
    }

    private func clamped(_ value: CGFloat) -> CGFloat {
        guard let scrollView, let document = scrollView.documentView else { return 0 }
        let room = document.frame.height - scrollView.contentView.bounds.height
        return min(max(value, 0), max(0, room))
    }

    func follow(_ delta: CGFloat) {
        if case .glide = motion { stop() }
        let isRunning = link != nil
        target = clamped((isRunning ? target : current) - delta)
        guard !isRunning else { return }
        motion = .follow
        start()
    }

    func glide(to offset: CGFloat, duration: CFTimeInterval, completion: @escaping () -> Void) {
        stop()
        target = clamped(offset)
        self.completion = completion
        guard duration > 0, abs(target - current) > 0.5 else {
            apply(target)
            return stop()
        }
        motion = .glide(from: current, duration: duration)
        start()
    }

    func jump(to offset: CGFloat) {
        stop()
        apply(clamped(offset))
    }

    func stop() {
        link?.invalidate()
        link = nil
        let finished = completion
        completion = nil
        finished?()
    }

    private func start() {
        guard let scrollView else { return stop() }
        position = current
        lastTime = CACurrentMediaTime()
        elapsed = 0
        let link = scrollView.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        switch motion {
        case .follow:
            position += (target - position) * (1 - exp(-(now - lastTime) / Self.smoothing))
            lastTime = now
            guard abs(target - position) >= 0.4 else {
                apply(target)
                return stop()
            }
            apply(position)
        case .glide(let from, let duration):
            // Une image en retard ralentit le mouvement d'un rien, au lieu de le faire sauter.
            elapsed += min(now - lastTime, Self.longestStep)
            lastTime = now
            let t = min(1, elapsed / duration)
            apply(from + (target - from) * CGFloat(Self.curve.value(at: t)))
            if t >= 1 { stop() }
        }
    }

    private static let curve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.22, y: 0.8), endControlPoint: UnitPoint(x: 0.24, y: 1))

    private func apply(_ offset: CGFloat) {
        guard let scrollView else { return }
        scrollView.contentView.scroll(to: CGPoint(x: scrollView.contentView.bounds.minX, y: offset))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }
}

/// Repère le défilement natif qui contient une page.
struct ScrollViewFinder: NSViewRepresentable {
    let scroller: SoftScroller

    final class Probe: NSView {
        var scroller: SoftScroller?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scroller?.scrollView = enclosingScrollView
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.scroller = scroller
        return probe
    }

    func updateNSView(_ probe: Probe, context: Context) {}
}

/// Donne au défilement amorti les gestes verticaux de la fenêtre ; deux doigts vers la droite
/// ramènent à l'accueil.
struct SettingsWheelMonitor: NSViewRepresentable {
    let motion: SettingsMotion

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.install(on: view, motion: motion)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) { coordinator.remove() }

    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor
    final class Coordinator {
        private enum Axis { case vertical, horizontal }
        private var monitor: Any?
        private var axis: Axis?

        func install(on view: NSView, motion: SettingsMotion) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                guard let self, let window = view?.window, event.window === window else { return event }
                return self.handle(event, motion: motion)
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        /// Rend nil quand le geste est pris en charge ici.
        func handle(_ event: NSEvent, motion: SettingsMotion) -> NSEvent? {
            let isWheel = event.phase.isEmpty && event.momentumPhase.isEmpty
            if isWheel || event.phase.contains(.began) || event.phase.contains(.mayBegin) { axis = nil }
            let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            if axis == nil, dx != 0 || dy != 0 { axis = abs(dx) > abs(dy) ? .horizontal : .vertical }
            guard !motion.isSearching else { return event }
            if axis == .horizontal { return handleBack(event, motion: motion) }
            guard motion.isOpen, dy != 0 else { return event }

            let scroller = motion.scroll.scroller
            guard Defaults[.settingsSoftness] == .damped,
                !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            else {
                scroller.stop()
                return event
            }
            // Une molette envoie des lignes, un trackpad des points.
            scroller.follow(event.hasPreciseScrollingDeltas ? dy : dy * 16)
            return nil
        }

        private func handleBack(_ event: NSEvent, motion: SettingsMotion) -> NSEvent? {
            guard Defaults[.swipeBetweenSettings] else { return event }
            // L'élan du trackpad ne compte pas : seuls les doigts posés déplacent la page.
            if event.momentumPhase.isEmpty, !event.phase.isEmpty {
                // Le sens des doigts, quel que soit le réglage « défilement naturel ».
                let dx = event.scrollingDeltaX
                motion.drag(by: event.isDirectionInvertedFromDevice ? dx : -dx)
            }
            if event.phase.contains(.ended) || event.phase.contains(.cancelled) { motion.endDrag() }
            return nil
        }
    }
}

/// Douceur « Aimantée » : à l'arrêt, la ligne la plus proche se pose sous l'en-tête.
struct RowMagnetBehavior: ScrollTargetBehavior {
    let isEnabled: Bool
    let rowHeight: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard isEnabled, context.axes == .vertical else { return }
        let maximum = max(0, context.contentSize.height - context.containerSize.height)
        guard target.rect.minY > 0, target.rect.minY < maximum else { return }
        target.rect.origin.y = min(maximum, (target.rect.minY / rowHeight).rounded() * rowHeight)
    }
}
