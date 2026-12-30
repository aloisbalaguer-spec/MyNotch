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

    static func frame(_ page: SettingsPage, in size: CGSize) -> CGRect {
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
            return row(small, index, wideTop + wideHeight + gap, room * shares.small)
        }
        if case .module(let module) = page {
            let modules = TabArrangement.current.all
            let cell = TabStrip.cell(width: width - 2 * tabsPadding, count: modules.count)
            return CGRect(
                x: insets.leading + tabsPadding + cell * CGFloat(modules.firstIndex(of: module) ?? 0) + (cell - TabStrip.iconSize) / 2,
                y: tabsTop + tabsTitleHeight + 6, width: TabStrip.iconSize, height: TabStrip.iconSize)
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
                    }
                }
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func tile(_ page: SettingsPage, _ size: CGSize) -> some View {
        switch page {
        case .style: LargeTile(page: page) { StyleTile(size: size) }
        case .closed: LargeTile(page: page) { ClosedTile() }
        case .alerts: LargeTile(page: page) { AlertsTile() }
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
                    Text("Tabs").font(.system(size: TextSize.title, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text("Drag to arrange, − or + to hide or show, click to set up")
                        .font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary)
                }
                Spacer()
                NotchCapsuleButton(title: "Bar appearance") { onOpen(.tabBar) }
            }
            .frame(height: MosaicGrid.tabsTitleHeight, alignment: .center)
            TabStrip(onOpen: onOpen)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MosaicGrid.tabsPadding)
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
                Text(page.label).font(.system(size: TextSize.title, weight: .semibold))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .padding(.horizontal, 15).padding(.bottom, 11)
            }
            .clipped()
    }
}

private struct SmallTile: View {
    let page: SettingsPage

    private var label: LocalizedStringKey { page == .header ? "Battery" : page.label }

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: page.icon).font(.system(size: TextSize.title, weight: .semibold)).frame(height: 18)
            Text(label).font(.system(size: TextSize.body, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 6)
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
                .scaleEffect(min(size.width * 0.88 / open.width, (size.height - 46) / height), anchor: .top)
                .frame(width: size.width, height: size.height, alignment: .top)
        }
        .allowsHitTesting(false)
    }
}

private struct ClosedTile: View {
    @StateObject private var vm = SettingsPreviewModel.make()

    var body: some View {
        ZStack(alignment: .top) {
            StageBackground()
            ClosedNotchPreview(vm: vm)
        }
        .allowsHitTesting(false)
    }
}

private struct AlertsTile: View {
    @Default(.eventNoticeLead) private var lead

    var body: some View {
        HStack(spacing: 10) {
            Capsule().fill(.tint).frame(width: 4, height: 20)
            Text("Upcoming event").lineLimit(1)
            Spacer(minLength: 8)
            Text("In \(lead) min").foregroundStyle(NotchTheme.secondary).fixedSize()
        }
        .font(.system(size: TextSize.body, weight: .semibold))
        .padding(.horizontal, 14).frame(height: 42)
        .background(RoundedRectangle(cornerRadius: Radius.small, style: .continuous).fill(.black))
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
