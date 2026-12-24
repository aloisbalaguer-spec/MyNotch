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

    @Default(.settingsPreviewShrink) private var shrinks
    @Default(.settingsEdgeFade) private var fades

    var body: some View {
        let stage = motion.currentStage(openHeight: openHeight, shrinks: shrinks)
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                StageBackground()
                NotchPreview(motion: motion, onSelectPage: onSelectPage, onSelectModule: onSelectModule)
                    .scaleEffect(stage.scale, anchor: .top)
            }
            .frame(height: stage.height, alignment: .top)
            .clipped()

            SlidingSegment(
                items: SettingsPage.allCases.map { SegmentOption($0, $0.label) }, selection: motion.page,
                progress: motion.progress, onSelect: onSelectPage
            )
            .frame(height: SettingsMotion.pageBarHeight)

            ModuleBar(onSelect: onSelectModule)
                .frame(height: SettingsMotion.subBarHeight, alignment: .top)
                .frame(height: SettingsMotion.subBarHeight * stage.subBar, alignment: .top)
                .opacity(stage.subBar)
                .clipped()
                .allowsHitTesting(stage.subBar > 0.9)
                .accessibilityHidden(stage.subBar < 0.9)
        }
        .frame(maxWidth: .infinity)
        .background(SettingsStyle.background)
        .overlay(alignment: .bottom) {
            LinearGradient(
                colors: [SettingsStyle.background, SettingsStyle.background.opacity(0)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 34)
            .offset(y: 34)
            .opacity(fades ? min(1, max(0, motion.scroll(motion.page).offset) / 40) : 0)
            .allowsHitTesting(false)
        }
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
    @Default(.moduleOrder) private var order
    @Default(.showMusic) private var music
    @Default(.showCalendar) private var calendar
    @Default(.boringShelf) private var shelf

    var body: some View {
        let modules = NotchViews.enabled(order: order, music: music, calendar: calendar, shelf: shelf)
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
    @Default(.cornerRadiusScaling) private var cornerRadiusScaling
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static func makeViewModel() -> BoringViewModel {
        let uuid = NSScreen.main?.displayUUID
        let vm = BoringViewModel(screenUUID: uuid)
        vm.hideOnClosed = false
        return vm
    }

    private var isOpen: Bool { SettingsPage.allCases[motion.progress.nearest] != .closed }

    private var openSize: CGSize {
        NotchMetrics.openSize(panel: panelSize, tabBar: tabBarStyle, closedHeight: vm.closedNotchSize.height)
    }

    private var closedLayout: ClosedNotchLayout {
        ClosedNotchLayout(
            left: closedLeftSlot, right: closedRightSlot, isMusicVisible: true,
            height: vm.closedNotchSize.height)
    }

    var body: some View {
        let flare = isOpen ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.bottom
        ZStack(alignment: .top) {
            if isOpen {
                OpenNotchView()
                    .environmentObject(vm)
                    .environment(\.isNotchPreview, true)
                    .frame(width: openSize.width - 2 * flare, height: openSize.height, alignment: .top)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .overlay { openZones }
                    .transition(.opacity)
            } else {
                ClosedNotchView(layout: closedLayout, notchWidth: vm.closedNotchSize.width)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, flare)
        .background(.black)
        .clipShape(
            NotchShape(
                topCornerRadius: isOpen && cornerRadiusScaling
                    ? cornerRadiusInsets.opened.top : cornerRadiusInsets.closed.top,
                bottomCornerRadius: isOpen && cornerRadiusScaling
                    ? cornerRadiusInsets.opened.bottom : cornerRadiusInsets.closed.bottom)
        )
        .fixedSize()
        .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: isOpen)
        .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: openSize)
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
        PreviewZone(isSelected: SettingsPage.allCases[motion.progress.nearest] == page, label: label) {
            onSelectPage(page)
            action()
        }
    }
}

private struct PreviewZone: View {
    let isSelected: Bool
    let label: LocalizedStringKey
    let action: () -> Void
    @State private var isHovering = false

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
