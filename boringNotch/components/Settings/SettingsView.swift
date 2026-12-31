//
//  SettingsView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//  Refait pour MyNotch : un accueil en mosaïque, dont chaque tuile s'agrandit en page.
//

import Defaults
import Sparkle
import SwiftUI

struct SettingsView: View {
    static let pageSpace = "settingsPage"

    let updaterController: SPUStandardUpdaterController?
    @State private var motion: SettingsMotion
    @State private var size = CGSize.zero
    @Default(.notchAccent) private var notchAccent
    @Default(.panelSize) private var panelSize
    @Default(.tabBarStyle) private var tabBarStyle

    @MainActor
    init(updaterController: SPUStandardUpdaterController? = nil, motion: SettingsMotion? = nil) {
        self.updaterController = updaterController
        _motion = State(initialValue: motion ?? SettingsMotion())
    }

    private var metrics: PreviewMetrics {
        let closedHeight = getClosedNotchSize(screenUUID: NSScreen.main?.displayUUID).height
        let open = NotchMetrics.openSize(panel: panelSize, closedHeight: closedHeight)
        return PreviewMetrics(
            open: CGSize(width: open.width, height: open.height + tabBarStyle.detachedHeight), window: size)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            SettingsMosaic(motion: motion, size: size, onOpen: open)
                .overlay(alignment: .topTrailing) {
                    SearchButton { motion.isSearching = true }.scaledPadding(.trailing, 26).scaledPadding(.top, 11)
                }
                .modifier(HomeRecede(motion: motion))
            SettingsPageLayer(motion: motion, metrics: metrics, updater: updaterController?.updater, onOpen: open)
                .modifier(PageReveal(motion: motion, size: size))
            if motion.isSearching {
                SettingsSearch(motion: motion) { open($0, row: $1) }.transition(.opacity)
            }
        }
        // Minimum à zéro : sinon le contenu, dessiné à la taille mesurée, empêche la mesure de rétrécir.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .animation(.easeOut(duration: 0.18), value: motion.isSearching)
        .background(SettingsStyle.background)
        .background(SettingsWheelMonitor(motion: motion))
        .background { shortcuts }
        .foregroundStyle(NotchTheme.text)
        .tint(notchAccent.color)
        .environment(\.notchAccent, notchAccent.color)
        .environment(motion)
        .settingsScale(for: size)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }

    private var shortcuts: some View {
        Group {
            Button("Search") { motion.isSearching = true }.keyboardShortcut("f")
            Button("Back") {
                if motion.isSearching { motion.isSearching = false } else { motion.close() }
            }
            .keyboardShortcut(.cancelAction)
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func open(_ page: SettingsPage) { open(page, row: nil) }

    private func open(_ page: SettingsPage, row: SettingsEntry?) {
        if case .module(let module) = page { Self.show(module) }
        motion.open(page, row: row?.title, isExpanded: row?.isExtra ?? false)
    }

    /// L'aperçu montre l'onglet réglé, s'il est affiché.
    static func show(_ module: NotchViews) {
        if NotchViews.enabled.contains(module) { BoringViewCoordinator.shared.currentView = module }
    }
}

// MARK: - De la tuile à la page

/// La page est à sa taille finale ; seule la fenêtre qui la montre s'agrandit depuis la tuile.
private struct PageReveal: ViewModifier {
    let motion: SettingsMotion
    let size: CGSize

    func body(content: Content) -> some View {
        content
            .modifier(Opening(progress: motion.reveal, tile: MosaicGrid.frame(motion.page, in: size)))
            .allowsHitTesting(motion.isOpen)
            .accessibilityHidden(!motion.isOpen)
    }

    private struct Opening: ViewModifier, Animatable {
        var progress: CGFloat
        let tile: CGRect

        nonisolated var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func body(content: Content) -> some View {
            content
                .clipShape(OpeningShape(progress: progress, tile: tile))
                // La tuile se fond dans la page pendant le tout début du mouvement.
                .opacity(min(1, progress * 5))
        }
    }

    private struct OpeningShape: Shape {
        let progress: CGFloat
        let tile: CGRect

        func path(in rect: CGRect) -> Path {
            func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * progress }
            let window = CGRect(
                x: mix(tile.minX, 0), y: mix(tile.minY, 0),
                width: mix(tile.width, rect.width), height: mix(tile.height, rect.height))
            return Path(roundedRect: window, cornerRadius: mix(MosaicGrid.radius, 0), style: .continuous)
        }
    }
}

/// L'accueil recule derrière la page.
private struct HomeRecede: ViewModifier {
    let motion: SettingsMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(1 - 0.05 * motion.reveal)
            .opacity(1 - Double(motion.reveal))
            .allowsHitTesting(!motion.isOpen)
            .accessibilityHidden(motion.isOpen)
    }
}

// MARK: - La page

private struct SettingsPageLayer: View {
    let motion: SettingsMotion
    let metrics: PreviewMetrics
    let updater: SPUUpdater?
    let onOpen: (SettingsPage) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            PageScrollView(motion: motion, metrics: metrics) {
                SettingsPageContent(page: motion.page, updater: updater, onOpen: onOpen)
                    .modifier(PageArrival())
                    .id(motion.page)
            }
            TopFade(motion: motion, metrics: metrics)
            BottomFade(motion: motion)
            SettingsHeader(motion: motion, metrics: metrics, onOpen: onOpen)
            HStack {
                StageButton(icon: "chevron.left", title: "Settings") { motion.close() }.padding(.leading, 84)
                Spacer()
                StageButton(icon: "magnifyingglass", title: "Search") { motion.isSearching = true }
                    .scaledPadding(.trailing, 14)
            }
            .scaledPadding(.top, 9)
        }
        .background(SettingsStyle.background)
    }
}

/// La nouvelle page monte en place. Pas de `transition` : elle gardait parfois l'ancienne page affichée.
private struct PageArrival: ViewModifier {
    @State private var hasArrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.opacity(hasArrived ? 1 : 0).offset(y: hasArrived ? 0 : 14)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { hasArrived = true } }
    }
}

private struct SettingsPageContent: View {
    let page: SettingsPage
    let updater: SPUUpdater?
    let onOpen: (SettingsPage) -> Void

    @Environment(\.settingsScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * scale) {
            HStack(spacing: 11) {
                if case .module(let module) = page {
                    ModuleBadge(module: module)
                } else {
                    PageBadge(icon: page.icon)
                }
                Text(page.label).scaledFont(TextSize.large, weight: .bold)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .scaledPadding(.top, 22)
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .style: StylePage()
        case .tabBar: TabBarPage(onOpen: onOpen)
        case .closed: ClosedPage()
        case .header: HeaderPage()
        case .alerts: AlertsPage()
        case .windows: WindowsPage()
        case .gestures: GesturesPage()
        case .profiles: ProfilesPage()
        case .general: GeneralPage(updater: updater)
        case .module(let module): ModulePage(module: module)
        }
    }
}

private struct PageScrollView<Content: View>: View {
    let motion: SettingsMotion
    let metrics: PreviewMetrics
    @ViewBuilder let content: () -> Content

    @Default(.settingsSoftness) private var softness
    @Default(.settingsPreviewShrink) private var shrinks
    @Environment(\.settingsScale) private var scale

    var body: some View {
        let scroll = motion.scroll
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                Color.clear.frame(height: metrics.height(motion.page))
                content().scaledFrame(maxWidth: SettingsStyle.columnWidth)
            }
            .frame(maxWidth: .infinity)
            .scaledPadding(.horizontal, 30)
            .scaledPadding(.bottom, 40)
            .coordinateSpace(name: SettingsView.pageSpace)
            .background(ScrollViewFinder(scroller: scroll.scroller))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView(axis: .vertical)) } action: { frame in
                scroll.contentHeight = frame.height
                scroll.offset = -frame.minY
            }
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .scrollTargetBehavior(
            RowMagnetBehavior(isEnabled: softness == .magnetic, rowHeight: SettingsStyle.rowHeight * scale)
        )
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { scroll.viewportHeight = $0 }
        .environment(
            \.settingsHeaderHeight,
            metrics.height(motion.page) - (shrinks ? metrics.shrinkRange(motion.page) : 0))
    }
}

private struct TopFade: View {
    let motion: SettingsMotion
    let metrics: PreviewMetrics
    @Default(.settingsPreviewShrink) private var shrinks
    @Default(.settingsEdgeFade) private var fades

    var body: some View {
        let offset = motion.scroll.offset
        LinearGradient(
            colors: [SettingsStyle.background, SettingsStyle.background.opacity(0)], startPoint: .top, endPoint: .bottom
        )
        .scaledFrame(height: 34)
        .opacity(fades ? min(1, max(0, offset) / 40) : 0)
        .padding(.top, metrics.stage(motion.page, offset: offset, shrinks: shrinks).height)
        .allowsHitTesting(false)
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
        .scaledFrame(height: 44)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .opacity(fades ? min(1, motion.scroll.remaining / 40) : 0)
        .allowsHitTesting(false)
    }
}

private struct StageButton: View {
    let icon: String
    let title: LocalizedStringKey
    let action: () -> Void

    @Environment(\.isSettingsNarrow) private var isNarrow

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).scaledFont(TextSize.caption, weight: .bold)
                if !isNarrow { Text(title).scaledFont(TextSize.body, weight: .semibold) }
            }
            .scaledPadding(.horizontal, 12).scaledFrame(height: 28)
            .background(Capsule().fill(Color(rgb: 0x0A0C12).opacity(0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }
}
