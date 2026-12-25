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

/// La barre « En bas ». Au repos la pastille est un voile discret ; sous le doigt elle se soulève
/// et devient une lentille.
struct GlassTabBar: View {
    static let gap: CGFloat = 13
    static let height: CGFloat = 48
    private static let cell = CGSize(width: 48, height: 38)
    private static let inset: CGFloat = 5

    let modules: [NotchViews]
    let progress: PagerProgress
    @Binding var selection: NotchViews

    @Default(.tabIconColor) private var iconColor
    /// Position sous le doigt, en onglets ; nil au repos.
    @State private var drag: CGFloat?
    /// Entre le relâchement et l'arrivée des pages, la pastille reste où elle a été posée.
    @State private var landing: CGFloat?

    static func width(count: Int) -> CGFloat { cell.width * CGFloat(count) + 2 * inset }

    private var position: CGFloat { drag ?? landing ?? progress.value }
    private var isLifted: Bool { drag != nil }

    var body: some View {
        let last = CGFloat(max(0, modules.count - 1))
        let place = Self.inset + min(max(position, 0), last) * Self.cell.width
        // Ordre : la barre, la pastille, puis les icônes, toujours nettes au-dessus du verre.
        NotchGlass(shape: Capsule())
            .frame(width: Self.width(count: modules.count), height: Self.height)
            .overlay(alignment: .leading) {
                Capsule().fill(.white.opacity(isLifted ? 0 : 0.16))
                    .frame(width: Self.cell.width, height: Self.cell.height)
                    .offset(x: place)
            }
            .overlay(alignment: .leading) {
                if isLifted { lens.offset(x: place - 8).transition(.opacity) }
            }
            .overlay { icons }
            .contentShape(Capsule())
            .gesture(slide(last: last))
            .onChange(of: progress.value) { _, value in
                if let landing, abs(value - landing) < 0.02 { self.landing = nil }
            }
            .environment(\.colorScheme, .dark)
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
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(iconColor.color)
                    .scaleEffect(isLifted && abs(position - CGFloat(index)) < 0.5 ? 1.18 : 1)
                    .frame(width: Self.cell.width, height: Self.cell.height)
                    .contentShape(Rectangle())
                    .accessibilityElement()
                    .accessibilityLabel(Text(module.label))
                    .accessibilityAddTraits(progress.nearest == index ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { selection = module }
                    .help(Text(module.label))
            }
        }
    }

    private func slide(last: CGFloat) -> some Gesture {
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
