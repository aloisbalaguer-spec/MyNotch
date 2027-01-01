//
//  SettingsMosaic.swift
//  MyNotch
//
//  L'accueil des réglages : des tuiles vivantes, chacune montrant son réglage du moment.
//

import Defaults
import SwiftUI

/// Place de chaque tuile : l'apparence, les onglets, puis le comportement.
enum MosaicGrid {
    static let radius = Radius.tile
    static let tabsPadding: CGFloat = 18
    /// Au-dessus des icônes : le titre et l'explication.
    static let tabsTitleHeight: CGFloat = 54
    private static let gap: CGFloat = 12
    private static let insets = EdgeInsets(top: 50, leading: 26, bottom: 26, trailing: 26)
    private static let tabsHeight = tabsTitleHeight + TabStrip.height + 12
    /// Partage de la hauteur qui reste, sous et sur les onglets.
    private static let shares: (style: CGFloat, wide: CGFloat, small: CGFloat) = (0.42, 0.33, 0.25)

    static let wide: [SettingsPage] = [.closed, .alerts]
    static let small: [SettingsPage] = [.windows, .gestures, .header, .profiles, .general]
    /// Les tuiles ; les réglages d'un onglet s'ouvrent depuis son icône.
    static let tiles: [SettingsPage] = [.style, .tabBar] + wide + small

    /// Part de la largeur prise par la tuile Général quand elle propose une nouvelle version.
    private static let updateShare: CGFloat = 0.387

    @MainActor
    static func frame(_ page: SettingsPage, in window: CGSize) -> CGRect {
        frame(page, in: window, isUpdateReady: SoftwareUpdate.shared.isAvailable)
    }

    static func frame(_ page: SettingsPage, in window: CGSize, isUpdateReady: Bool) -> CGRect {
        let scale = SettingsScale.value(for: window)
        // Cette page n'a pas de tuile à elle : elle sort de Général.
        return frame(page == .updates ? .general : page, isUpdateReady, unscaled: CGSize(width: window.width / scale, height: window.height / scale))
            .applying(CGAffineTransform(scaleX: scale, y: scale))
    }

    private static func frame(_ page: SettingsPage, _ isUpdateReady: Bool, unscaled size: CGSize) -> CGRect {
        let width = max(0, size.width - insets.leading - insets.trailing)
        let room = max(0, size.height - insets.top - insets.bottom - tabsHeight - 3 * gap)
        let style = room * shares.style, wideHeight = room * shares.wide
        let tabsTop = insets.top + style + gap, wideTop = tabsTop + tabsHeight + gap
        func row(_ pages: [SettingsPage], _ index: Int, _ y: CGFloat, _ height: CGFloat) -> CGRect {
            let cell = max(0, width - gap * CGFloat(pages.count - 1)) / CGFloat(pages.count)
            return CGRect(x: insets.leading + CGFloat(index) * (cell + gap), y: y, width: cell, height: height)
        }
        if let index = wide.firstIndex(of: page) { return row(wide, index, wideTop, wideHeight) }
        if let index = small.firstIndex(of: page) {
            let y = wideTop + wideHeight + gap, height = room * shares.small
            guard isUpdateReady else { return row(small, index, y, height) }
            let last = CGFloat(small.count - 1), widest = width * updateShare
            let cell = max(0, width - widest - gap * last) / last
            return CGRect(
                x: insets.leading + CGFloat(index) * (cell + gap), y: y,
                width: page == .general ? widest : cell, height: height)
        }
        if case .module(let module) = page {
            let modules = TabArrangement.current.all
            let cell = TabStrip.cell(width: width - 2 * tabsPadding, count: modules.count)
            let icon = TabStrip.iconSize(cell: cell)
            return CGRect(
                x: insets.leading + tabsPadding + cell * CGFloat(modules.firstIndex(of: module) ?? 0) + (cell - icon) / 2,
                y: tabsTop + tabsTitleHeight + 6, width: icon, height: icon)
        }
        return page == .style
            ? CGRect(x: insets.leading, y: insets.top, width: width, height: style)
            : CGRect(x: insets.leading, y: tabsTop, width: width, height: tabsHeight)
    }
}

struct SettingsMosaic: View {
    let motion: SettingsMotion
    let size: CGSize
    let onOpen: (SettingsPage) -> Void

    private let update = SoftwareUpdate.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(MosaicGrid.tiles) { page in
                let frame = MosaicGrid.frame(page, in: size)
                Group {
                    if page == .tabBar {
                        TabsTile(onOpen: onOpen)
                    } else {
                        Button { onOpen(page) } label: { tile(page, frame.size) }
                            .buttonStyle(TileStyle())
                            .accessibilityLabel(Text(page.label))
                            .overlay {
                                if page == .general, update.isAvailable {
                                    UpdateTile(generalWidth: generalWidth, onOpen: onOpen).transition(.opacity)
                                }
                            }
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: update.isAvailable)
    }

    /// « Général » garde la largeur des petites tuiles voisines.
    private var generalWidth: CGFloat { MosaicGrid.frame(.profiles, in: size).width }

    @ViewBuilder
    private func tile(_ page: SettingsPage, _ size: CGSize) -> some View {
        switch page {
        case .style: LargeTile(page: page) { StyleTile(size: size) }
        case .closed: LargeTile(page: page) { ClosedTile(size: size) }
        case .alerts: LargeTile(page: page) { AlertsTile(size: size) }
        case .general where update.isAvailable:
            SmallTile(page: page).frame(width: generalWidth).frame(maxWidth: .infinity, alignment: .leading)
        default: SmallTile(page: page)
        }
    }
}

/// La tuile est l'outil : les onglets s'y rangent sans ouvrir de page.
private struct TabsTile: View {
    let onOpen: (SettingsPage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tabs").scaledFont(TextSize.title, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text("Drag to arrange, − or + to hide or show, click to set up")
                        .scaledFont(TextSize.body).foregroundStyle(NotchTheme.secondary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer()
                NotchCapsuleButton(title: "Bar appearance") { onOpen(.tabBar) }
            }
            .scaledFrame(height: MosaicGrid.tabsTitleHeight)
            TabStrip(onOpen: onOpen)
            Spacer(minLength: 0)
        }
        .scaledPadding(.horizontal, MosaicGrid.tabsPadding)
        .background(SettingsStyle.card, in: RoundedRectangle(cornerRadius: MosaicGrid.radius, style: .continuous))
    }
}

private struct TileStyle: ButtonStyle {
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: MosaicGrid.radius, style: .continuous)
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SettingsStyle.card)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(isHovering ? 0.32 : 0.05), lineWidth: 1.5) }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .offset(y: isHovering && !reduceMotion && !configuration.isPressed ? -2 : 0)
            .animation(.easeOut(duration: 0.2), value: isHovering)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .onHover { isHovering = $0 }
    }
}

private struct LargeTile<Content: View>: View {
    let page: SettingsPage
    @ViewBuilder let content: () -> Content

    var body: some View {
        Color.clear
            .overlay { content().accessibilityHidden(true) }
            .overlay(alignment: .bottomLeading) {
                Text(page.label).scaledFont(TextSize.title, weight: .semibold)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .scaledPadding(.horizontal, 15).scaledPadding(.bottom, 11)
            }
            .clipped()
    }
}

private struct SmallTile: View {
    let page: SettingsPage

    private var label: LocalizedStringKey { page == .header ? "Battery" : page.label }

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: page.icon).scaledFont(TextSize.title, weight: .semibold).scaledFrame(height: 18)
            Text(label).scaledFont(TextSize.body, weight: .semibold).lineLimit(1).minimumScaleFactor(0.75)
        }
        .scaledPadding(.horizontal, 6)
    }
}

// MARK: - Contenu des grandes tuiles

private struct StyleTile: View {
    let size: CGSize

    @StateObject private var vm = SettingsPreviewModel.make()
    @Default(.panelSize) private var panelSize
    @Default(.tabBarStyle) private var tabBarStyle

    var body: some View {
        let open = NotchMetrics.openSize(panel: panelSize, closedHeight: vm.closedNotchSize.height)
        let height = open.height + tabBarStyle.detachedHeight
        ZStack(alignment: .top) {
            StageBackground()
            OpenNotchPreview(vm: vm, size: open)
                .scaleEffect(min(size.width * 0.88 / open.width, (size.height - 18) / height), anchor: .top)
                .frame(width: size.width, height: size.height, alignment: .top)
        }
        .allowsHitTesting(false)
    }
}

private struct ClosedTile: View {
    let size: CGSize

    /// Encoche fermée la plus large, avec ses deux côtés occupés.
    private static let widest: CGFloat = 340
    @StateObject private var vm = SettingsPreviewModel.make()

    var body: some View {
        ZStack(alignment: .top) {
            StageBackground()
            ClosedNotchPreview(vm: vm)
                .scaleEffect(min(2.2, size.width * 0.85 / Self.widest, max(1, size.height / 110)), anchor: .top)
        }
        .allowsHitTesting(false)
    }
}

/// Des exemples des annonces activées, autant que la tuile peut en montrer.
private struct AlertsTile: View {
    let size: CGSize

    @Default(.eventNoticeLead) private var lead
    @Default(.showEventNotice) private var showsEvent
    @Default(.showTimerNotice) private var showsTimer
    @Default(.showBluetoothNotice) private var showsBluetooth
    @Default(.showRainNotice) private var showsRain
    @Default(.showLowBatteryNotice) private var showsLowBattery
    @Environment(\.settingsScale) private var scale

    private static let rowHeight: CGFloat = 42
    private static let gap: CGFloat = 8
    private static let titleSpace: CGFloat = 38

    private struct Example: Identifiable {
        let id: String
        let value: Text
    }

    private var examples: [Example] {
        [
            showsEvent ? Example(id: "Upcoming event", value: Text("In \(lead) min")) : nil,
            showsTimer ? Example(id: "Timer finished", value: Text(verbatim: "25 min")) : nil,
            showsBluetooth ? Example(id: "Bluetooth device connected", value: Text(verbatim: "80 %")) : nil,
            showsRain ? Example(id: "Rain within the hour", value: Text("In \(15) min")) : nil,
            showsLowBattery ? Example(id: "Low battery", value: Text(verbatim: "20 %")) : nil,
        ].compactMap { $0 }
    }

    private var room: Int {
        max(1, Int((size.height / scale - Self.titleSpace) / (Self.rowHeight + Self.gap)))
    }

    var body: some View {
        VStack(spacing: Self.gap * scale) {
            ForEach(examples.prefix(room)) { example in
                HStack(spacing: 10) {
                    Capsule().fill(.tint).scaledFrame(width: 4, height: 20)
                    Text(LocalizedStringKey(example.id)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    example.value.foregroundStyle(NotchTheme.secondary).fixedSize()
                }
                .scaledFont(TextSize.body, weight: .semibold)
                .scaledPadding(.horizontal, 14).scaledFrame(height: Self.rowHeight)
                .background(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).fill(.black))
            }
        }
        .scaledPadding(.all, 14)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
