//
//  OpenNotchView.swift
//  MyNotch
//
//  L'encoche ouverte : en-tête, onglets et panneaux.
//

import Defaults
import SwiftUI

struct OpenNotchView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var webcamManager = WebcamManager.shared
    private var progress: PagerProgress { vm.pager }

    @EnabledModules private var modules
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.panelSize) private var panelSize
    @Default(.swipeBetweenTabs) private var swipeBetweenTabs
    @Default(.showMirror) private var showMirror
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    private var isCameraShown: Bool {
        !isPreview && showMirror && webcamManager.cameraAvailable && vm.isCameraExpanded
    }

    var body: some View {
        VStack(spacing: 0) {
            BoringHeader {
                if tabBarStyle == .icons {
                    tabBar
                } else {
                    PaneTitle(module: coordinator.currentView).padding(.leading, 4)
                }
            }
            .frame(height: NotchMetrics.headerHeight(closedHeight: vm.effectiveClosedNotchHeight))

            HStack(spacing: 0) {
                if modules.isEmpty {
                    NotchEmptyPane(icon: "square.dashed", message: "No tab enabled")
                } else {
                NotchPager(
                    selection: $coordinator.currentView, modules: modules, progress: progress,
                    isSwipeEnabled: swipeBetweenTabs
                ) { module in
                    pane(module)
                        .padding(.horizontal, 18)
                        .environment(\.notchAccent, module.accent)
                        .tint(module.accent)
                }
                .id(modules)
                }

                if isCameraShown {
                    CameraPreviewView(webcamManager: webcamManager)
                        .aspectRatio(1, contentMode: .fit)
                        .padding(.trailing, 18)
                        .transition(.opacity)
                }
            }
            .environment(\.notchScale, panelSize.scale)
            .frame(height: NotchMetrics.paneHeight * panelSize.scale)
            .padding(.top, 8 * panelSize.scale)
            .padding(.bottom, 16 * panelSize.scale)
            .animation(NotchTheme.openAnimation, value: isCameraShown)
        }
        .foregroundStyle(NotchTheme.text)
        .background {
            PaneBackdrops(modules: modules, progress: progress)
                // Jusqu'aux bords de l'encoche, dont la forme découpe le reste.
                .padding(.horizontal, -cornerRadiusInsets.opened.top)
        }
        .environment(\.notchAccent, notchAccent.color)
    }

    private var tabBar: some View {
        TabSelectionView(
            modules: modules, progress: progress, cellWidth: TabSelectionView.cellWidth(
                count: modules.count, room: (panelSize.width - vm.closedNotchSize.width) / 2 - 20),
            selection: $coordinator.currentView)
    }

    @ViewBuilder
    private func pane(_ module: NotchViews) -> some View {
        switch module {
        case .music: MusicPane()
        case .calendar: CalendarView()
        case .timer: TimersPane()
        case .stopwatch: StopwatchPane()
        case .weather: WeatherPane()
        case .bluetooth: BluetoothPane()
        case .shelf: ShelfView()
        case .apps: AppsPane()
        case .notes: NotesPane()
        case .clipboard: ClipboardPane()
        case .mac: MacPane()
        case .finance: FinancePane()
        }
    }
}

/// Le nom de l'app sous la souris ; celui de l'onglet est déjà dans la barre.
private struct PaneTitle: View {
    let module: NotchViews

    var body: some View {
        if module == .apps, let app = AppLauncher.shared.hovered {
            AppCaption(app: app)
        }
    }
}

/// Message centré d'un panneau sans contenu : ce qu'il faut faire, puis ce qui se passera.
struct NotchEmptyPane: View {
    let icon: String
    var title: LocalizedStringKey?
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: TextSize.large)).foregroundStyle(NotchTheme.secondary)
            VStack(spacing: 4) {
                if let title { Text(title).font(.system(size: TextSize.title, weight: .semibold)) }
                Text(message).font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 400)
            if let actionTitle { NotchCapsuleButton(title: actionTitle, action: action) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
