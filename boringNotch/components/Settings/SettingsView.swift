//
//  SettingsView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//  Refait pour MyNotch : aperçu en direct et huit pages côte à côte.
//

import Defaults
import Sparkle
import SwiftUI

struct SettingsView: View {
    static let pageSpace = "settingsPage"

    let updaterController: SPUStandardUpdaterController?
    private let startModule: NotchViews?
    private let startPage: SettingsPage
    @State private var motion: SettingsMotion

    // Pas observé : l'encoche change souvent, et toutes les pages seraient refaites.
    private let coordinator = BoringViewCoordinator.shared
    @Default(.notchAccent) private var notchAccent
    @Default(.panelSize) private var panelSize
    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.swipeBetweenSettings) private var swipeBetweenSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @MainActor
    init(updaterController: SPUStandardUpdaterController? = nil, motion: SettingsMotion? = nil, startModule: NotchViews? = nil) {
        self.startModule = startModule
        self.updaterController = updaterController
        let motion = motion ?? SettingsMotion()
        startPage = motion.page
        _motion = State(initialValue: motion)
    }

    private var openHeight: CGFloat {
        NotchMetrics.openSize(
            panel: panelSize, tabBar: tabBarStyle,
            closedHeight: getClosedNotchSize(screenUUID: NSScreen.main?.displayUUID).height
        ).height
    }

    var body: some View {
        ZStack(alignment: .top) {
            NotchPager(
                selection: $motion.page, start: startPage, modules: SettingsPage.allCases, progress: motion.progress,
                isSwipeEnabled: swipeBetweenSettings, skipsMiddle: true
            ) { page in
                SettingsPageView(
                    scroll: motion.scroll(page),
                    topInset: SettingsMotion.headerHeight(for: page, openHeight: openHeight),
                    shrinkRange: SettingsMotion.shrinkRange(openHeight),
                    onScroll: { if page == .content { followSection() } }
                ) { content(page) }
                .overlay(alignment: .top) {
                    PageTop(page: page, motion: motion, openHeight: openHeight, onSelectModule: show)
                }
            }
            BottomFade(motion: motion)
            SettingsHeader(
                motion: motion, openHeight: openHeight, onSelectPage: { motion.page = $0 },
                onSelectModule: show)
        }
        .onChange(of: openHeight, initial: true) { motion.openHeight = openHeight }
        .background(SettingsStyle.background)
        .background(SettingsWheelMonitor(motion: motion))
        .foregroundStyle(NotchTheme.text)
        .tint(notchAccent.color)
        .environment(\.notchAccent, notchAccent.color)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
        .task {
            guard let startModule else { return }
            // Les rubriques doivent être mesurées avant de pouvoir y glisser.
            try? await Task.sleep(for: .milliseconds(300))
            show(startModule)
        }
        .frame(minWidth: 820, minHeight: 560)
    }

    @ViewBuilder
    private func content(_ page: SettingsPage) -> some View {
        switch page {
        case .tabs: TabsPage()
        case .content: ContentPage(scroll: motion.scroll(.content))
        case .panel: PanelPage()
        case .closed: ClosedPage()
        case .gestures: GesturesPage()
        case .alerts: AlertsPage()
        case .profiles: ProfilesPage()
        case .general: GeneralPage(updater: updaterController?.updater)
        }
    }

    private func show(_ module: NotchViews) {
        coordinator.currentView = module
        motion.show(module, openHeight: openHeight, reduceMotion: reduceMotion)
    }

    /// L'aperçu montre la rubrique en cours de lecture.
    private func followSection() {
        if let module = motion.readSection(openHeight: openHeight), module != coordinator.currentView {
            coordinator.currentView = module
        }
    }
}

private struct SettingsPageView<Content: View>: View {
    let scroll: PageScroll
    let topInset: CGFloat
    let shrinkRange: CGFloat
    let onScroll: () -> Void
    @ViewBuilder let content: () -> Content

    @Default(.settingsSoftness) private var softness
    @Default(.settingsPreviewShrink) private var shrinks

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                Color.clear.frame(height: topInset)
                VStack(alignment: .leading, spacing: 0) { content() }
                    .frame(maxWidth: SettingsStyle.columnWidth)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 30)
            .padding(.bottom, 24)
            // Même une page courte peut défiler assez pour garder l'aperçu réduit en y arrivant.
            .frame(minHeight: shrinks ? scroll.viewportHeight + shrinkRange : nil, alignment: .top)
            .coordinateSpace(name: SettingsView.pageSpace)
            .background(ScrollViewFinder(scroller: scroll.scroller))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView(axis: .vertical)) } action: { frame in
                scroll.contentHeight = frame.height
                scroll.offset = -frame.minY
                onScroll()
            }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .scrollTargetBehavior(
            RowMagnetBehavior(isEnabled: softness == .magnetic, rowHeight: SettingsStyle.rowHeight)
        )
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.viewportHeight = $0 }
    }
}

private struct BottomFade: View {
    let motion: SettingsMotion
    @Default(.settingsEdgeFade) private var fades

    var body: some View {
        LinearGradient(
            colors: [SettingsStyle.background.opacity(0), SettingsStyle.background],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: 44)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .opacity(fades ? min(1, motion.scroll(motion.page).remaining / 40) : 0)
        .allowsHitTesting(false)
    }
}
