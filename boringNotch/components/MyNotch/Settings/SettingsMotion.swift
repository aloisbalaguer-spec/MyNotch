//
//  SettingsMotion.swift
//  MyNotch
//
//  Le mouvement des réglages : position des pages, en-tête qui se réduit, défilement amorti.
//

import AppKit
import Defaults
import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
    case tabs, content, panel, closed, gestures, alerts, profiles, general

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .tabs: return "Tabs"
        case .content: return "Content"
        case .panel: return "Panel"
        case .closed: return "Closed"
        case .gestures: return "Gestures"
        case .alerts: return "Alerts"
        case .profiles: return "Profiles"
        case .general: return "General"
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
    static let settingsSlideToSection = Key<Bool>("settingsSlideToSection", default: true)
    static let swipeBetweenSettings = Key<Bool>("swipeBetweenSettings", default: true)
}

/// Ce que l'en-tête lit pendant un défilement ; un objet par page, pour ne redessiner que lui.
@MainActor
@Observable
final class PageScroll {
    var offset: CGFloat = 0
    var contentHeight: CGFloat = 0
    var viewportHeight: CGFloat = 0
    @ObservationIgnored let scroller = SoftScroller()
    @ObservationIgnored var sectionTops: [NotchViews: CGFloat] = [:]

    var remaining: CGFloat { max(0, contentHeight - viewportHeight - offset) }
}

@MainActor
@Observable
final class SettingsMotion {
    static let pageBarHeight: CGFloat = 54
    static let subBarHeight: CGFloat = 46

    var page: SettingsPage = .content
    let progress = PagerProgress()
    @ObservationIgnored let scrolls = Dictionary(
        uniqueKeysWithValues: SettingsPage.allCases.map { ($0, PageScroll()) })
    /// Vrai après un clic sur une rubrique, jusqu'au prochain geste : en bas de page, deux rubriques
    /// sont visibles ensemble et c'est celle qu'on a choisie qui doit rester sélectionnée.
    @ObservationIgnored private var isPinned = false

    func scroll(_ page: SettingsPage) -> PageScroll { scrolls[page]! }

    /// Aperçu au repos (haut de page) et réduit (page défilée).
    struct Stage {
        let full: CGFloat, reduced: CGFloat, fullScale: CGFloat, reducedScale: CGFloat
    }

    static func stage(for page: SettingsPage, openHeight: CGFloat) -> Stage {
        page == .closed
            ? Stage(full: 96, reduced: 96, fullScale: 1.6, reducedScale: 1.6)
            : Stage(
                full: openHeight * 0.84 + 20, reduced: openHeight * 0.42 + 14,
                fullScale: 0.84, reducedScale: 0.42)
    }

    static func headerHeight(for page: SettingsPage, openHeight: CGFloat) -> CGFloat {
        stage(for: page, openHeight: openHeight).full + pageBarHeight
            + (page == .content ? subBarHeight : 0)
    }

    /// Hauteur et échelle de l'aperçu, mélangées entre les deux pages visibles pendant un geste.
    func currentStage(openHeight: CGFloat, shrinks: Bool) -> (height: CGFloat, scale: CGFloat, subBar: CGFloat) {
        let pages = SettingsPage.allCases
        let position = min(max(progress.value, 0), CGFloat(pages.count - 1))
        let lower = Int(position)
        let t = position - CGFloat(lower)
        func measure(_ page: SettingsPage) -> (CGFloat, CGFloat) {
            let stage = Self.stage(for: page, openHeight: openHeight)
            let range = stage.full - stage.reduced
            let used = shrinks ? min(max(scroll(page).offset, 0), range) : 0
            let ratio = range > 0 ? used / range : 0
            return (stage.full - used, stage.fullScale + (stage.reducedScale - stage.fullScale) * ratio)
        }
        let a = measure(pages[lower]), b = measure(pages[min(lower + 1, pages.count - 1)])
        let content = CGFloat(pages.firstIndex(of: .content) ?? 0)
        return (
            a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t, 1 - min(1, abs(position - content))
        )
    }

    // MARK: Rubriques de la page Contenu

    func show(_ module: NotchViews, openHeight: CGFloat, reduceMotion: Bool) {
        let content = scroll(.content)
        guard let top = content.sectionTops[module] else { return }
        let stage = Self.stage(for: .content, openHeight: openHeight)
        let height = Defaults[.settingsPreviewShrink] ? stage.reduced : stage.full
        let isFirst = content.sectionTops.values.min() == top
        let target = isFirst ? 0 : top - height - Self.pageBarHeight - Self.subBarHeight
        let isAnimated = Defaults[.settingsSlideToSection] && !reduceMotion
        isPinned = true
        content.scroller.glide(to: target, duration: isAnimated ? 0.7 : 0) {}
    }

    func userDidScroll() { isPinned = false }

    /// Rubrique lue : la ligne de lecture descend avec la page, pour que la dernière soit atteignable.
    func readSection(openHeight: CGFloat) -> NotchViews? {
        guard !isPinned, page == .content else { return nil }
        let content = scroll(.content)
        let header = currentStage(openHeight: openHeight, shrinks: Defaults[.settingsPreviewShrink]).height
            + Self.pageBarHeight + Self.subBarHeight
        let maximum = content.contentHeight - content.viewportHeight
        let ratio = maximum > 0 ? min(max(content.offset / maximum, 0), 1) : 0
        let line = content.offset + header + 40 + max(0, content.viewportHeight - header - 80) * ratio
        return content.sectionTops.filter { $0.value <= line }.max { $0.value < $1.value }?.key
            ?? content.sectionTops.min { $0.value < $1.value }?.key
    }
}

// MARK: - Défilement amorti

/// Pilote un défilement vertical natif : la page rejoint le doigt en douceur et s'arrête sans rebond.
@MainActor
final class SoftScroller: NSObject {
    weak var scrollView: NSScrollView?

    private enum Motion {
        case follow
        case glide(from: CGFloat, start: CFTimeInterval, duration: CFTimeInterval)
    }

    private static let smoothing: CFTimeInterval = 0.095
    private var motion = Motion.follow
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private var position: CGFloat = 0
    private var target: CGFloat = 0
    private var completion: (() -> Void)?

    private var current: CGFloat { scrollView?.contentView.bounds.minY ?? 0 }

    private func clamped(_ value: CGFloat) -> CGFloat {
        guard let scrollView, let document = scrollView.documentView else { return 0 }
        return min(max(value, 0), max(0, document.frame.height - scrollView.contentView.bounds.height))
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
        motion = .glide(from: current, start: CACurrentMediaTime(), duration: duration)
        start()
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
        case .glide(let from, let start, let duration):
            let t = min(1, (now - start) / duration)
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

/// Donne au défilement amorti les gestes verticaux de la fenêtre ; les gestes horizontaux
/// restent au système, qui fait glisser les pages.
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

        /// Rend nil quand le défilement amorti s'occupe du geste.
        func handle(_ event: NSEvent, motion: SettingsMotion) -> NSEvent? {
            let isWheel = event.phase.isEmpty && event.momentumPhase.isEmpty
            if isWheel || event.phase.contains(.began) || event.phase.contains(.mayBegin) { axis = nil }
            let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            if axis == nil, dx != 0 || dy != 0 { axis = abs(dx) > abs(dy) ? .horizontal : .vertical }
            guard axis == .vertical, dy != 0 else { return event }

            motion.userDidScroll()
            let scroller = motion.scroll(motion.page).scroller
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
