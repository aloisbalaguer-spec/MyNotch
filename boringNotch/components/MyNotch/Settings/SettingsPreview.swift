//
//  SettingsPreview.swift
//  MyNotch
//
//  Le haut d'une page : la vraie encoche, dessinée en petit, dont chaque zone se règle d'un clic.
//

import Defaults
import SwiftUI

enum SettingsPreviewModel {
    static func make() -> BoringViewModel {
        let vm = BoringViewModel(screenUUID: NSScreen.main?.displayUUID)
        vm.hideOnClosed = false
        return vm
    }
}

struct StageBackground: View {
    var body: some View {
        ZStack {
            Color(rgb: 0x22365F)
            RadialGradient(
                colors: [Color(rgb: 0x5C86C6), .clear], center: UnitPoint(x: 0.12, y: 0), startRadius: 0, endRadius: 480)
            RadialGradient(
                colors: [Color(rgb: 0x6F62C9).opacity(0.9), .clear], center: UnitPoint(x: 0.95, y: 0.35),
                startRadius: 0, endRadius: 420)
        }
    }
}

// MARK: - Les formes de l'encoche

struct OpenNotchPreview: View {
    @ObservedObject var vm: BoringViewModel
    let size: CGSize
    /// Présent : les icônes de la barre du bas se cliquent.
    var onSelect: ((NotchViews) -> Void)?

    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @EnabledModules private var modules
    @Default(.cornerRadiusScaling) private var cornerRadiusScaling
    @Default(.tabBarStyle) private var tabBarStyle

    var body: some View {
        let radii = cornerRadiusScaling ? cornerRadiusInsets.opened : cornerRadiusInsets.closed
        let shape = NotchShape(topCornerRadius: radii.top, bottomCornerRadius: radii.bottom)
        VStack(spacing: GlassTabBar.gap) {
            OpenNotchView()
                .environmentObject(vm)
                .environment(\.isNotchPreview, true)
                .frame(width: max(0, size.width - 2 * cornerRadiusInsets.opened.top), height: size.height, alignment: .top)
                .frame(width: size.width)
                .background { OpenNotchBackground(shape: shape, isOpen: true) }
                .clipShape(shape)
                .allowsHitTesting(false)
            if tabBarStyle == .bottom, !modules.isEmpty {
                GlassTabBar(
                    modules: modules, progress: vm.pager,
                    selection: Binding(get: { coordinator.currentView }, set: { onSelect?($0) }))
            }
        }
        .fixedSize()
        // La vraie encoche ne suit pas la taille de cette fenêtre.
        .environment(\.settingsScale, 1)
        .accessibilityHidden(true)
    }
}

struct ClosedNotchPreview: View {
    @ObservedObject var vm: BoringViewModel
    @Default(.closedLeftSlot) private var left
    @Default(.closedRightSlot) private var right

    var body: some View {
        let layout = ClosedNotchLayout(
            left: left, right: right, isMusicVisible: true, isTimerVisible: true, isWeatherVisible: true,
            shelfCount: 3, isAutomatic: false, openTasks: 3, height: vm.closedNotchSize.height)
        ClosedNotchView(layout: layout, notchWidth: vm.closedNotchSize.width)
            .environment(\.isNotchPreview, true)
            .modifier(ClosedShape())
    }
}

private struct ClosedShape: ViewModifier {
    func body(content: Content) -> some View {
        content.fixedSize()
            .padding(.horizontal, cornerRadiusInsets.closed.bottom)
            .background(.black)
            .clipShape(
                NotchShape(topCornerRadius: cornerRadiusInsets.closed.top, bottomCornerRadius: cornerRadiusInsets.closed.bottom))
            .accessibilityHidden(true)
    }
}

/// Une annonce d'exemple.
private struct NoticePreview: View {
    @ObservedObject var vm: BoringViewModel
    private var glass = OpenNotchGlass()

    init(vm: BoringViewModel) { self.vm = vm }

    var body: some View {
        let notice = NotchNotice(
            subject: "exemple", content: .timerEnd(.timer(minutes: 25)), priority: .timer, duration: 0)
        if glass.isOn {
            VStack(spacing: NoticeDrop.gap) {
                Color.clear.frame(width: vm.closedNotchSize.width, height: vm.closedNotchSize.height)
                    .modifier(ClosedShape())
                NoticeDrop(notice: notice)
            }
            .accessibilityHidden(true)
        } else {
            ClosedNoticeView(
                notice: notice, notchWidth: vm.closedNotchSize.width, height: vm.closedNotchSize.height
            )
            .modifier(ClosedShape())
        }
    }
}

// MARK: - En haut d'une page

struct SettingsHeader: View {
    let motion: SettingsMotion
    let metrics: PreviewMetrics
    let onOpen: (SettingsPage) -> Void

    @StateObject private var vm = SettingsPreviewModel.make()
    @Default(.panelSize) private var panelSize
    @Default(.tabBarStyle) private var tabBarStyle

    var body: some View {
        let shape = motion.page.previewShape
        let size = NotchMetrics.openSize(panel: panelSize, closedHeight: vm.closedNotchSize.height)
        PreviewStage(motion: motion, metrics: metrics) {
            // Les trois restent prêtes : en reconstruire une coûtait plusieurs images.
            ZStack(alignment: .top) {
                OpenNotchPreview(vm: vm, size: size) { onOpen(.page(for: $0)) }
                    .overlay(alignment: .top) { zones(size) }
                    .modifier(PreviewVisibility(isShown: shape == .open))
                ClosedNotchPreview(vm: vm).modifier(PreviewVisibility(isShown: shape == .closed))
                NoticePreview(vm: vm).allowsHitTesting(false).modifier(PreviewVisibility(isShown: shape == .notice))
            }
        }
    }

    /// Zones cliquables : la barre d'onglets, les boutons et le contenu.
    private func zones(_ size: CGSize) -> some View {
        VStack(spacing: 0) {
            HStack {
                if tabBarStyle == .icons { zone(.tabBar).frame(width: 210) }
                Spacer()
                zone(.header).frame(width: 130)
            }
            .frame(height: NotchMetrics.headerHeight(closedHeight: vm.closedNotchSize.height))
            CurrentModuleZone(motion: motion, onOpen: onOpen)
        }
        .padding(.horizontal, 8 + cornerRadiusInsets.opened.top).padding(.bottom, 8)
        .frame(width: size.width, height: size.height)
    }

    private func zone(_ page: SettingsPage) -> some View {
        PreviewZone(page: page, isSelected: motion.page == page) { onOpen(page) }
    }
}

private struct CurrentModuleZone: View {
    let motion: SettingsMotion
    let onOpen: (SettingsPage) -> Void
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    var body: some View {
        let page = SettingsPage.page(for: coordinator.currentView)
        PreviewZone(page: page, isSelected: motion.page == page) { onOpen(page) }
    }
}

private struct PreviewVisibility: ViewModifier {
    let isShown: Bool

    func body(content: Content) -> some View {
        content.scaleEffect(isShown ? 1 : 0.9, anchor: .top).opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown).accessibilityHidden(!isShown)
    }
}

/// Seule partie recalculée pendant un défilement : l'encoche elle-même est reçue toute faite.
private struct PreviewStage<Preview: View>: View {
    let motion: SettingsMotion
    let metrics: PreviewMetrics
    let preview: Preview

    @Default(.settingsPreviewShrink) private var shrinks

    init(motion: SettingsMotion, metrics: PreviewMetrics, @ViewBuilder preview: () -> Preview) {
        self.motion = motion
        self.metrics = metrics
        self.preview = preview()
    }

    var body: some View {
        let stage = metrics.stage(motion.page, offset: motion.scroll.offset, shrinks: shrinks)
        ZStack(alignment: .top) {
            StageBackground().opacity(motion.page.previewShape == .none ? 0 : 1)
            preview.scaleEffect(stage.scale, anchor: .top)
        }
        // L'encoche, dessinée à sa vraie taille, ne doit pas élargir la fenêtre.
        .frame(minWidth: 0, maxWidth: .infinity)
        .frame(height: stage.height, alignment: .top)
        .clipped()
    }
}

private struct PreviewZone: View {
    let page: SettingsPage
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: Radius.block)
                .strokeBorder(.tint.opacity(isSelected ? 0.9 : (isHovering ? 0.6 : 0)), lineWidth: 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.2), value: isSelected)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .accessibilityLabel(Text(page.label))
        .help(Text(page.label))
    }
}
