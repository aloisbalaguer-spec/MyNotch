//
//  NotchGlass.swift
//  MyNotch
//
//  Le verre d'Apple et la barre d'onglets posée sous l'encoche.
//

import Defaults
import SwiftUI

extension Defaults.Keys {
    /// 1 : verre transparent d'Apple ; 0 : son verre normal, plus dépoli.
    static let glassClarity = Key<Double>("glassClarity", default: 1)
    /// Part de noir dans le verre.
    static let glassTint = Key<Double>("glassTint", default: 0.5)
    static let tabIconColor = Key<NotchAccent>("tabIconColor", default: .graphite)
}

/// Verre réglable. Apple n'offre que deux niveaux : le normal est dosé par-dessus le transparent.
struct NotchGlass<S: Shape>: View {
    let shape: S
    @Default(.glassClarity) private var clarity
    @Default(.glassTint) private var tint

    var body: some View {
        if #available(macOS 26, *) {
            ZStack {
                Color.clear.glassEffect(tint > 0 ? .clear.tint(.black.opacity(tint)) : .clear, in: shape)
                if clarity < 1 { Color.clear.glassEffect(.regular, in: shape).opacity(1 - clarity) }
            }
        } else {
            // Avant macOS 26, le verre d'Apple n'existe pas : flou du système, dosé pareil.
            shape.fill(.ultraThinMaterial).opacity(1 - 0.35 * clarity)
                .overlay(shape.fill(.black.opacity(tint)))
                .overlay(shape.stroke(.white.opacity(0.16), lineWidth: 1))
        }
    }
}

/// La barre « En bas » : au repos, l'icône et le nom de l'onglet ouvert. À l'approche de la souris elle
/// s'élargit et montre toutes les icônes ; sous le doigt, la pastille devient une lentille.
struct GlassTabBar: View {
    static let gap: CGFloat = 13
    static let height: CGFloat = 48
    /// Place du nom de l'onglet survolé, sous la barre ouverte.
    static let nameHeight: CGFloat = 28
    private static let restHeight: CGFloat = 32
    private static let cell = CGSize(width: 48, height: 38)
    private static let inset: CGFloat = 5

    let modules: [NotchViews]
    let progress: PagerProgress
    @Binding var selection: NotchViews

    @Default(.tabIconColor) private var iconColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isNotchPreview) private var isPreview
    @FocusState private var isFocused: Bool
    /// Position sous le doigt, en onglets ; nil au repos.
    @State private var drag: CGFloat?
    /// Entre le relâchement et l'arrivée des pages, la pastille reste où elle a été posée.
    @State private var landing: CGFloat?
    @State private var isNear = false
    @State private var hovered: Int?
    @State private var restWidth: CGFloat = 120
    @State private var leaving: Task<Void, Never>?

    #if DEBUG
    static var isOpenForCheck = false
    #endif

    static func width(count: Int) -> CGFloat { cell.width * CGFloat(count) + 2 * inset }

    private var position: CGFloat { drag ?? landing ?? progress.value }
    private var isLifted: Bool { drag != nil }
    private var isOpen: Bool {
        #if DEBUG
        if Self.isOpenForCheck { return true }
        #endif
        return isNear || isLifted || isFocused
    }
    private var last: CGFloat { CGFloat(max(0, modules.count - 1)) }

    var body: some View {
        let openWidth = Self.width(count: modules.count)
        // Ordre : la barre, la pastille, puis les icônes, toujours nettes au-dessus du verre.
        NotchGlass(shape: Capsule())
            .frame(width: isOpen ? openWidth : restWidth, height: isOpen ? Self.height : Self.restHeight)
            .overlay { rest.scaleEffect(isOpen ? 1.2 : 1).opacity(isOpen ? 0 : 1) }
            .overlay { tabs(openWidth).scaleEffect(isOpen ? 1 : 0.72).opacity(isOpen ? 1 : 0) }
            .overlay(alignment: .bottom) { name.offset(y: Self.nameHeight) }
            .background(alignment: .top) { approach(openWidth) }
            .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: isOpen)
            .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: restWidth)
            .focusable(!isPreview, interactions: .activate)
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(.leftArrow) { step(-1) }
            .onKeyPress(.rightArrow) { step(1) }
            .onChange(of: progress.value) { _, value in
                if let landing, abs(value - landing) < 0.02 { self.landing = nil }
            }
            .onDisappear { leaving?.cancel() }
            .environment(\.colorScheme, .dark)
            // Au repos les icônes sont invisibles : VoiceOver garde quand même tous les onglets.
            .accessibilityRepresentation {
                HStack {
                    ForEach(modules) { module in
                        Button { selection = module } label: { Text(module.label) }
                            .accessibilityAddTraits(module == selection ? .isSelected : [])
                    }
                }
            }
    }

    // MARK: Au repos

    private var rest: some View {
        HStack(spacing: 7) {
            if modules.indices.contains(progress.nearest) {
                let module = modules[progress.nearest]
                Image(systemName: module.icon).font(.system(size: TextSize.title, weight: .semibold))
                Text(module.label).font(.system(size: TextSize.body, weight: .semibold))
            }
        }
        .foregroundStyle(iconColor.color)
        .fixedSize()
        .padding(.horizontal, 15)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { restWidth = $0 }
        .allowsHitTesting(false)
    }

    /// Presque transparent : la souris est attendue sur toute la largeur de la barre ouverte.
    private func approach(_ width: CGFloat) -> some View {
        Color.black.opacity(0.01)
            .frame(width: width, height: Self.gap + Self.height)
            .offset(y: -Self.gap)
            .onHover(perform: near)
    }

    private func near(_ isInside: Bool) {
        leaving?.cancel()
        if isInside { return isNear = true }
        // Un court passage dehors ne referme pas la barre sous la souris.
        leaving = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            isNear = false
            hovered = nil
        }
    }

    // MARK: Ouverte

    private func tabs(_ width: CGFloat) -> some View {
        let place = Self.inset + min(max(position, 0), last) * Self.cell.width
        return icons
            .frame(width: width, height: Self.height)
            .background(alignment: .leading) {
                if isLifted { lens.offset(x: place - 8).transition(.opacity) }
            }
            .background(alignment: .leading) {
                Capsule().fill(.white.opacity(isLifted ? 0 : 0.16))
                    .frame(width: Self.cell.width, height: Self.cell.height)
                    .offset(x: place)
            }
            .contentShape(Capsule())
            .gesture(slide)
            .onContinuousHover { phase in
                if case .active(let point) = phase {
                    let index = Int((point.x - Self.inset) / Self.cell.width)
                    hovered = modules.indices.contains(index) ? index : nil
                }
                // Au-dessus des icônes, la zone d'approche ne reçoit plus la souris.
                if case .active = phase { near(true) } else { near(false) }
            }
            .allowsHitTesting(isOpen)
    }

    @ViewBuilder
    private var name: some View {
        let index = isLifted ? Int(position.rounded()) : hovered
        if isOpen, let index, modules.indices.contains(index) {
            Text(modules[index].label).font(.system(size: TextSize.body, weight: .semibold)).foregroundStyle(.white)
                .fixedSize()
                .padding(.horizontal, 11).frame(height: 22)
                .background(Capsule().fill(.black.opacity(0.8)))
                .offset(x: (CGFloat(index) - last / 2) * Self.cell.width)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    private var lens: some View {
        Group {
            if #available(macOS 26, *) {
                Color.clear.glassEffect(.clear.interactive(), in: .capsule)
            } else {
                Capsule().fill(.white.opacity(0.2))
            }
        }
        .frame(width: Self.cell.width + 16, height: Self.cell.height + 18)
        .allowsHitTesting(false)
    }

    private var icons: some View {
        HStack(spacing: 0) {
            ForEach(Array(modules.enumerated()), id: \.element) { index, module in
                Image(systemName: module.icon)
                    .font(.system(size: TextSize.large, weight: .medium))
                    .foregroundStyle(iconColor.color)
                    .scaleEffect(isLifted && abs(position - CGFloat(index)) < 0.5 ? 1.18 : 1)
                    .frame(width: Self.cell.width, height: Self.cell.height)
            }
        }
    }

    private func step(_ delta: Int) -> KeyPress.Result {
        guard let index = modules.firstIndex(of: selection), modules.indices.contains(index + delta) else { return .ignored }
        selection = modules[index + delta]
        return .handled
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let raw = (value.location.x - Self.inset) / Self.cell.width - 0.5
                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) { drag = min(max(raw, 0), last) }
            }
            .onEnded { _ in
                let target = (drag ?? progress.value).rounded()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                    landing = abs(progress.value - target) < 0.02 ? nil : target
                    drag = nil
                }
                if modules.indices.contains(Int(target)) { selection = modules[Int(target)] }
            }
    }
}

/// Sous l'encoche ouverte : la barre « En bas », et la bulle d'une annonce à côté d'elle.
struct UnderNotchBar: View {
    @ObservedObject var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    private let notices = NoticeCenter.shared
    @EnabledModules private var modules
    @Default(.tabBarStyle) private var style
    @Default(.showOpenNotchHUD) private var showLevels

    private var level: sneakPeek? {
        coordinator.sneakPeek.show && coordinator.sneakPeek.type.isLevel && showLevels ? coordinator.sneakPeek : nil
    }

    private var hasBar: Bool { style == .bottom && !modules.isEmpty }

    var body: some View {
        if hasBar || level != nil || notices.current != nil {
            HStack(spacing: NoticeBubble.gap) {
                if hasBar {
                    GlassTabBar(modules: modules, progress: vm.pager, selection: $coordinator.currentView)
                }
                if let level {
                    LevelBubble(type: level.type, value: level.value).transition(bubble)
                } else if let notice = notices.current {
                    NoticeBubble(notice: notice).id(notice.subject).transition(bubble)
                }
            }
            .animation(NotchTheme.openAnimation, value: level != nil)
            .padding(.top, GlassTabBar.gap)
            // Presque transparent : la souris traverse l'écart sans fermer l'encoche.
            .background(Color.black.opacity(0.01))
        }
    }

    private var bubble: AnyTransition { .scale(scale: 0.6, anchor: .leading).combined(with: .opacity) }
}
