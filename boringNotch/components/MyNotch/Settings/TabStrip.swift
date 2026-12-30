//
//  TabStrip.swift
//  MyNotch
//
//  Tous les onglets sur une ligne, à ranger directement : glisser pour déplacer, − pour cacher, + pour remettre.
//

import Defaults
import SwiftUI

/// L'ordre et les onglets cachés, sans affichage : facile à vérifier.
struct TabArrangement: Equatable {
    private(set) var shown: [NotchViews]
    private(set) var hidden: [NotchViews]

    /// Les cachés sont toujours montrés à la fin.
    var all: [NotchViews] { shown + hidden }

    static var current: TabArrangement {
        let modules = NotchViews.available(order: Defaults[.moduleOrder], tools: Defaults[.timeTools])
        return TabArrangement(
            shown: modules.filter { Defaults[$0.visibilityKey] }, hidden: modules.filter { !Defaults[$0.visibilityKey] })
    }

    func moving(_ module: NotchViews, to index: Int) -> TabArrangement {
        guard shown.contains(module), shown.indices.contains(index) else { return self }
        var updated = shown.filter { $0 != module }
        updated.insert(module, at: index)
        return TabArrangement(shown: updated, hidden: hidden)
    }

    /// Il reste toujours au moins un onglet.
    func canToggle(_ module: NotchViews) -> Bool { hidden.contains(module) || shown.count > 1 }

    func toggling(_ module: NotchViews) -> TabArrangement {
        guard canToggle(module) else { return self }
        return hidden.contains(module)
            ? TabArrangement(shown: shown + [module], hidden: hidden.filter { $0 != module })
            : TabArrangement(shown: shown.filter { $0 != module }, hidden: [module] + hidden)
    }

    /// Un onglet caché garde son contenu : seul son affichage change.
    @MainActor
    func save() {
        Defaults[.moduleOrder] = NotchViews.normalized(all)
        for module in shown where !Defaults[module.visibilityKey] { module.setShown(true) }
        for module in hidden where Defaults[module.visibilityKey] { module.setShown(false) }
    }
}

extension NotchViews {
    /// Sous une icône, la place manque pour les noms longs.
    var shortLabel: LocalizedStringKey {
        switch self {
        case .apps: return "Apps short"
        case .clipboard: return "Copies"
        case .mac: return "Mac"
        default: return label
        }
    }

    @MainActor
    func setShown(_ isShown: Bool) {
        Defaults[visibilityKey] = isShown
        // L'aperçu et l'encoche ne restent pas sur un onglet retiré.
        let enabled = NotchViews.enabled, coordinator = BoringViewCoordinator.shared
        if !enabled.contains(coordinator.currentView), let first = enabled.first { coordinator.currentView = first }
    }
}

struct TabStrip: View {
    static let height: CGFloat = 76
    private static let largestIcon: CGFloat = TextSize.hero
    /// Entre deux icônes, pour le bouton − ou +.
    private static let iconGap: CGFloat = 9
    private static let space = "tabStrip"

    let onOpen: (SettingsPage) -> Void

    @EnabledModules private var enabledModules
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settingsScale) private var scale
    @FocusState private var focus: NotchViews?
    /// Le contour n'apparaît que si on se sert du clavier.
    @State private var usesKeyboard = false
    /// L'ordre pendant le glisser, enregistré au relâchement.
    @State private var draft: TabArrangement?
    @State private var dragged: (module: NotchViews, x: CGFloat)?

    static func cell(width: CGFloat, count: Int) -> CGFloat { width / CGFloat(max(1, count)) }
    static func iconSize(cell: CGFloat) -> CGFloat { min(largestIcon, cell - iconGap) }

    var body: some View {
        // Lu ici pour se redessiner quand un onglet change ailleurs.
        let _ = enabledModules
        let arrangement = draft ?? .current
        GeometryReader { geo in
            let cell = Self.cell(width: geo.size.width, count: arrangement.all.count)
            ZStack(alignment: .topLeading) {
                ForEach(NotchViews.allCases.filter(arrangement.all.contains)) { module in
                    item(module, arrangement, cell)
                }
            }
            .coordinateSpace(name: Self.space)
            .animation(reduceMotion ? nil : .timingCurve(0.22, 0.8, 0.24, 1, duration: 0.3), value: arrangement)
        }
        .scaledFrame(height: Self.height)
    }

    private func item(_ module: NotchViews, _ arrangement: TabArrangement, _ cell: CGFloat) -> some View {
        let index = arrangement.all.firstIndex(of: module) ?? 0
        let isShown = arrangement.shown.contains(module), isDragged = dragged?.module == module
        let x = isDragged ? (dragged?.x ?? 0) : CGFloat(index) * cell
        return TabStripItem(
            module: module, iconSize: max(0, Self.iconSize(cell: cell / scale)), isShown: isShown, isLifted: isDragged, isFocused: usesKeyboard && focus == module,
            canToggle: arrangement.canToggle(module)
        ) {
            arrangement.toggling(module).save()
        }
        .frame(width: cell, height: Self.height * scale, alignment: .top)
        .contentShape(Rectangle())
        .onTapGesture { onOpen(.page(for: module)) }
        .gesture(reorder(module, cell), including: isShown ? .all : .subviews)
        .focusable()
        .focused($focus, equals: module)
        .focusEffectDisabled()
        .onKeyPress(.tab) {
            usesKeyboard = true
            return .ignored
        }
        .onKeyPress(.leftArrow) { move(module, by: -1) }
        .onKeyPress(.rightArrow) { move(module, by: 1) }
        .onKeyPress(.space) {
            arrangement.toggling(module).save()
            return .handled
        }
        .onKeyPress(.return) {
            onOpen(.page(for: module))
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel(Text(module.label))
        .accessibilityValue(Text(isShown ? "Shown" : "Hidden"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen(.page(for: module)) }
        .accessibilityAction(named: Text(isShown ? "Hide" : "Show")) { arrangement.toggling(module).save() }
        .accessibilityAction(named: Text("Move left")) { _ = move(module, by: -1) }
        .accessibilityAction(named: Text("Move right")) { _ = move(module, by: 1) }
        .offset(x: x)
        .zIndex(isDragged ? 1 : 0)
    }

    private func move(_ module: NotchViews, by delta: Int) -> KeyPress.Result {
        usesKeyboard = true
        let arrangement = TabArrangement.current
        guard let index = arrangement.shown.firstIndex(of: module), arrangement.shown.indices.contains(index + delta)
        else { return .ignored }
        arrangement.moving(module, to: index + delta).save()
        return .handled
    }

    private func reorder(_ module: NotchViews, _ cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let arrangement = draft ?? .current
                let start = CGFloat(TabArrangement.current.shown.firstIndex(of: module) ?? 0) * cell
                let last = max(0, arrangement.shown.count - 1)
                let x = min(max(start + value.translation.width, 0), CGFloat(last) * cell)
                dragged = (module, x)
                draft = arrangement.moving(module, to: min(max(Int((x / cell).rounded()), 0), last))
            }
            .onEnded { _ in
                draft?.save()
                withAnimation(reduceMotion ? nil : .timingCurve(0.22, 0.8, 0.24, 1, duration: 0.25)) {
                    dragged = nil
                    draft = nil
                }
            }
    }
}

private struct TabStripItem: View {
    let module: NotchViews
    let iconSize: CGFloat
    let isShown: Bool
    let isLifted: Bool
    let isFocused: Bool
    let canToggle: Bool
    let onToggle: () -> Void

    @State private var isHovering = false
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
        VStack(spacing: 6) {
            Image(systemName: module.icon).scaledFont(TextSize.large, weight: .semibold)
                .foregroundStyle(isShown ? module.accent : NotchTheme.secondary)
                .scaledFrame(width: iconSize, height: iconSize)
                .background(shape.fill(.white.opacity(isHovering || isLifted ? 0.16 : 0.08)))
                .overlay { if isFocused { shape.strokeBorder(.tint, lineWidth: 2) } }
                .opacity(isShown ? 1 : 0.45)
                .overlay(alignment: .topLeading) { badge.offset(x: -6, y: -6) }
            Text(module.shortLabel).scaledFont(TextSize.caption, weight: .semibold).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(isShown ? NotchTheme.text : NotchTheme.secondary)
                .scaledPadding(.horizontal, 2)
        }
        .scaledPadding(.top, 6)
        .scaleEffect(isLifted ? 1.1 : 1)
        .shadow(color: .black.opacity(isLifted ? 0.4 : 0), radius: 8, y: 4)
        .animation(.easeOut(duration: 0.15), value: isLifted)
        .onHover { isHovering = $0 }
    }

    private var badge: some View {
        Button(action: onToggle) {
            Image(systemName: isShown ? "minus" : "plus").scaledFont(TextSize.caption, weight: .bold)
                .foregroundStyle(NotchTheme.onAccent)
                .scaledFrame(width: 18, height: 18)
                .background(Circle().fill(isShown ? AnyShapeStyle(Color(rgb: 0xC9CAD1)) : AnyShapeStyle(.tint)))
                .padding(4).contentShape(Circle()).padding(-4)
        }
        .buttonStyle(NotchPressStyle())
        .opacity(canToggle ? 1 : 0)
        .disabled(!canToggle)
        .help(Text(isShown ? "Hide" : "Show"))
    }
}
