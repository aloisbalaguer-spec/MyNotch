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
    @State private var progress = PagerProgress()

    @Default(.showCalendar) private var showCalendar
    @Default(.boringShelf) private var showShelf
    @Default(.showMusic) private var showMusic
    @Default(.moduleOrder) private var moduleOrder
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.panelSize) private var panelSize
    @Default(.swipeBetweenTabs) private var swipeBetweenTabs
    @Default(.showMirror) private var showMirror
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    private var modules: [NotchViews] {
        NotchViews.enabled(
            order: moduleOrder, music: showMusic, calendar: showCalendar, shelf: showShelf)
    }

    private var isCameraShown: Bool {
        !isPreview && showMirror && webcamManager.cameraAvailable && vm.isCameraExpanded
    }

    var body: some View {
        VStack(spacing: 0) {
            BoringHeader {
                if tabBarStyle == .icons {
                    tabBar
                } else {
                    Text(coordinator.currentView.label)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.text)
                        .padding(.leading, 4)
                }
            }
            .frame(height: NotchMetrics.headerHeight(closedHeight: vm.effectiveClosedNotchHeight))

            if tabBarStyle == .names {
                tabBar.frame(height: tabBarStyle.extraHeight, alignment: .bottom)
            }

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

            if tabBarStyle == .bottom {
                tabBar.frame(height: tabBarStyle.extraHeight, alignment: .top)
            }
        }
        .foregroundStyle(NotchTheme.text)
        .environment(\.notchAccent, notchAccent.color)
    }

    private var tabBar: some View {
        TabSelectionView(
            modules: modules, style: tabBarStyle, progress: progress,
            selection: $coordinator.currentView)
    }

    @ViewBuilder
    private func pane(_ module: NotchViews) -> some View {
        switch module {
        case .music: MusicPane()
        case .calendar: CalendarView()
        case .shelf: ShelfView()
        }
    }
}

/// Message centré d'un panneau sans contenu.
struct NotchEmptyPane: View {
    let icon: String
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey?
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 22)).foregroundStyle(NotchTheme.secondary)
            Text(message).font(.system(size: 13)).foregroundStyle(NotchTheme.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle { NotchCapsuleButton(title: actionTitle, action: action) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
