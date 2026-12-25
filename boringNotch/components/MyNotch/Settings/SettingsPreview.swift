//
//  SettingsPreview.swift
//  MyNotch
//
//  L'en-tête des réglages : la vraie encoche, dessinée en petit, dont chaque zone se règle d'un clic.
//

import Defaults
import SwiftUI

struct SettingsHeader: View {
    let motion: SettingsMotion
    let openHeight: CGFloat
    let onSelectPage: (SettingsPage) -> Void
    let onSelectModule: (NotchViews) -> Void

    var body: some View {
        VStack(spacing: 0) {
            PreviewStage(motion: motion, openHeight: openHeight) {
                NotchPreview(motion: motion, onSelectPage: onSelectPage, onSelectModule: onSelectModule)
            }
            PageBar(motion: motion, onSelect: onSelectPage)
                .frame(height: SettingsMotion.pageBarHeight)
        }
        .frame(maxWidth: .infinity)
        .background(SettingsStyle.background)
    }
}

/// Seule partie recalculée pendant un défilement : l'encoche elle-même est reçue toute faite.
private struct PreviewStage<Preview: View>: View {
    let motion: SettingsMotion
    let openHeight: CGFloat
    let preview: Preview

    @Default(.settingsPreviewShrink) private var shrinks
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(motion: SettingsMotion, openHeight: CGFloat, @ViewBuilder preview: () -> Preview) {
        self.motion = motion
        self.openHeight = openHeight
        self.preview = preview()
    }

    var body: some View {
        let page = SettingsPage.allCases[motion.progress.nearest]
        let stage = motion.stage(for: page, openHeight: openHeight, shrinks: shrinks)
        ZStack(alignment: .top) {
            StageBackground()
            preview
                .scaleEffect(stage.scale, anchor: .top)
                .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: page == .closed)
        }
        .frame(height: stage.height, alignment: .top)
        .clipped()
    }
}

private struct PageBar: View {
    let motion: SettingsMotion
    let onSelect: (SettingsPage) -> Void

    var body: some View {
        SlidingSegment(
            items: SettingsPage.allCases.map { SegmentOption($0, $0.label) }, selection: motion.page,
            progress: motion.progress, onSelect: onSelect)
    }
}

/// Sous l'en-tête, et glissant avec la page : ses rubriques s'il y en a, puis le fondu du haut.
struct PageTop: View {
    let page: SettingsPage
    let motion: SettingsMotion
    let openHeight: CGFloat
    let onSelectModule: (NotchViews) -> Void

    @Default(.settingsPreviewShrink) private var shrinks
    @Default(.settingsEdgeFade) private var fades

    var body: some View {
        VStack(spacing: 0) {
            if page == .content {
                ModuleBar(onSelect: onSelectModule)
                    .frame(height: SettingsMotion.subBarHeight, alignment: .top)
                    .frame(maxWidth: .infinity)
                    .background(SettingsStyle.background)
            }
            LinearGradient(
                colors: [SettingsStyle.background, SettingsStyle.background.opacity(0)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 34)
            .opacity(fades ? min(1, max(0, motion.scroll(page).offset) / 40) : 0)
            .allowsHitTesting(false)
        }
        .padding(
            .top,
            motion.stage(for: page, openHeight: openHeight, shrinks: shrinks).height + SettingsMotion.pageBarHeight)
    }
}

private struct StageBackground: View {
    var body: some View {
        RadialGradient(
            colors: [Color(rgb: 0x33507F), Color(rgb: 0x18233A)], center: .top, startRadius: 0, endRadius: 520)
    }
}

/// Les rubriques de la page Contenu : la pastille suit l'onglet montré dans l'aperçu.
private struct ModuleBar: View {
    let onSelect: (NotchViews) -> Void
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @EnabledModules private var modules

    var body: some View {
        if !modules.isEmpty {
            SlidingSegment(
                items: modules.map { SegmentOption($0, $0.label) }, selection: coordinator.currentView, onSelect: onSelect)
        }
    }
}

struct NotchPreview: View {
    let motion: SettingsMotion
    let onSelectPage: (SettingsPage) -> Void
    let onSelectModule: (NotchViews) -> Void

    @StateObject private var vm = Self.makeViewModel()
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Default(.panelSize) private var panelSize
    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.closedLeftSlot) private var closedLeftSlot
    @Default(.closedRightSlot) private var closedRightSlot

    private static func makeViewModel() -> BoringViewModel {
        let uuid = NSScreen.main?.displayUUID
        let vm = BoringViewModel(screenUUID: uuid)
        vm.hideOnClosed = false
        return vm
    }

    private var openSize: CGSize {
        NotchMetrics.openSize(panel: panelSize, tabBar: tabBarStyle, closedHeight: vm.closedNotchSize.height)
    }

    private var closedLayout: ClosedNotchLayout {
        ClosedNotchLayout(
            left: closedLeftSlot, right: closedRightSlot, isMusicVisible: true, isTimerVisible: true, isWeatherVisible: true,
            height: vm.closedNotchSize.height)
    }

    var body: some View {
        PreviewMorph(
            motion: motion, openSize: openSize, closedHeight: closedLayout.height
        ) {
            OpenNotchView()
                .environmentObject(vm)
                .environment(\.isNotchPreview, true)
                .frame(
                    width: openSize.width - 2 * cornerRadiusInsets.opened.top, height: openSize.height, alignment: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay { openZones }
        } closed: {
            ClosedNotchView(layout: closedLayout, notchWidth: vm.closedNotchSize.width)
                .fixedSize()
        }
    }

    /// Zones cliquables : les onglets et le contenu.
    private var openZones: some View {
        let header = NotchMetrics.headerHeight(closedHeight: vm.closedNotchSize.height)
        return VStack(spacing: 0) {
            switch tabBarStyle {
            case .icons:
                HStack {
                    zone(.tabs, "Set up tabs").frame(width: 210)
                    Spacer()
                }
                .frame(height: header)
                contentZone
            case .names:
                Color.clear.frame(height: header)
                zone(.tabs, "Set up tabs").frame(height: tabBarStyle.extraHeight + 4)
                contentZone
            case .bottom:
                Color.clear.frame(height: header)
                contentZone
                zone(.tabs, "Set up tabs").frame(height: tabBarStyle.extraHeight)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var contentZone: some View {
        zone(.content, "Set up content") { onSelectModule(coordinator.currentView) }
    }

    private func zone(
        _ page: SettingsPage, _ label: LocalizedStringKey, then action: @escaping () -> Void = {}
    ) -> some View {
        PreviewZone(motion: motion, page: page, label: label) {
            onSelectPage(page)
            action()
        }
    }
}

/// Passe d'une forme à l'autre. Les deux restent prêtes : en reconstruire une coûtait plusieurs images.
private struct PreviewMorph<Open: View, Closed: View>: View {
    let motion: SettingsMotion
    let openSize: CGSize
    let closedHeight: CGFloat
    let open: Open
    let closed: Closed

    @State private var closedWidth: CGFloat = 0
    @Default(.cornerRadiusScaling) private var cornerRadiusScaling
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        motion: SettingsMotion, openSize: CGSize, closedHeight: CGFloat,
        @ViewBuilder open: () -> Open, @ViewBuilder closed: () -> Closed
    ) {
        self.motion = motion
        self.openSize = openSize
        self.closedHeight = closedHeight
        self.open = open()
        self.closed = closed()
    }

    var body: some View {
        let isOpen = SettingsPage.allCases[motion.progress.nearest] != .closed
        let radii = isOpen && cornerRadiusScaling ? cornerRadiusInsets.opened : cornerRadiusInsets.closed
        Color.black
            .frame(
                width: isOpen ? openSize.width : closedWidth + 2 * cornerRadiusInsets.closed.bottom,
                height: isOpen ? openSize.height : closedHeight)
            .overlay(alignment: .top) {
                open.opacity(isOpen ? 1 : 0).allowsHitTesting(isOpen).accessibilityHidden(!isOpen)
            }
            .overlay(alignment: .top) {
                closed.opacity(isOpen ? 0 : 1).accessibilityHidden(isOpen)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { closedWidth = $0 }
            }
            .clipShape(NotchShape(topCornerRadius: radii.top, bottomCornerRadius: radii.bottom))
            .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: isOpen)
            .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: openSize)
    }
}

private struct PreviewZone: View {
    let motion: SettingsMotion
    let page: SettingsPage
    let label: LocalizedStringKey
    let action: () -> Void
    @State private var isHovering = false

    private var isSelected: Bool { SettingsPage.allCases[motion.progress.nearest] == page }

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.tint.opacity(isSelected ? 1 : (isHovering ? 0.6 : 0)), lineWidth: 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.2), value: isSelected)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .accessibilityLabel(Text(label))
        .help(Text(label))
    }
}
