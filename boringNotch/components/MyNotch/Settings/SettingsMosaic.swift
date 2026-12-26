//
//  SettingsMosaic.swift
//  MyNotch
//
//  L'accueil des réglages : des tuiles vivantes, chacune montrant son réglage du moment.
//

import Defaults
import SwiftUI

/// Place de chaque tuile, sur une grille de 8 par 8.
enum MosaicGrid {
    static let radius: CGFloat = 22
    private static let gap: CGFloat = 12
    private static let insets = EdgeInsets(top: 50, leading: 26, bottom: 26, trailing: 26)

    private static func cell(_ page: SettingsPage) -> (x: Int, y: Int, width: Int, height: Int) {
        switch page {
        case .style: return (0, 0, 4, 4)
        case .module(.music): return (4, 0, 2, 2)
        case .module(.weather): return (6, 0, 2, 2)
        case .module(.timer), .module(.stopwatch): return (4, 2, 2, 2)
        case .module(.calendar): return (6, 2, 2, 2)
        case .closed: return (0, 4, 4, 2)
        case .alerts: return (4, 4, 4, 2)
        case .tabBar: return (0, 6, 2, 2)
        case .module(.bluetooth): return (2, 6, 2, 1)
        case .module(.mac): return (2, 7, 2, 1)
        case .module(.shelf): return (4, 6, 1, 1)
        case .module(.apps): return (5, 6, 1, 1)
        case .module(.notes): return (4, 7, 1, 1)
        case .module(.clipboard): return (5, 7, 1, 1)
        case .header: return (6, 6, 1, 1)
        case .gestures: return (7, 6, 1, 1)
        case .profiles: return (6, 7, 1, 1)
        case .general: return (7, 7, 1, 1)
        }
    }

    static func frame(_ page: SettingsPage, in size: CGSize) -> CGRect {
        let cell = cell(page)
        let width = max(0, size.width - insets.leading - insets.trailing + gap) / 8
        let height = max(0, size.height - insets.top - insets.bottom + gap) / 8
        return CGRect(
            x: insets.leading + width * CGFloat(cell.x), y: insets.top + height * CGFloat(cell.y),
            width: max(0, width * CGFloat(cell.width) - gap), height: max(0, height * CGFloat(cell.height) - gap))
    }
}

struct SettingsMosaic: View {
    let motion: SettingsMotion
    let size: CGSize
    let onOpen: (SettingsPage) -> Void

    @EnabledModules private var modules

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(SettingsPage.allCases) { page in
                let frame = MosaicGrid.frame(page, in: size)
                Button { onOpen(page) } label: { tile(page, frame.size) }
                    .buttonStyle(TileStyle())
                    .accessibilityLabel(Text(page.label))
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func tile(_ page: SettingsPage, _ size: CGSize) -> some View {
        switch page {
        case .style:
            LargeTile(page: page) { StyleTile(size: size) }
        case .closed:
            LargeTile(page: page) { ClosedTile() }
        case .alerts:
            LargeTile(page: page) { AlertsTile() }
        case .tabBar:
            LargeTile(page: page) { TabBarTile(modules: modules) }
        case .module(let module) where [.shelf, .apps, .notes, .clipboard].contains(module):
            SmallTile(page: page, isDimmed: !modules.contains(module))
        case .header, .gestures, .profiles, .general:
            SmallTile(page: page)
        case .module(let module) where [.bluetooth, .mac].contains(module):
            WideTile(page: page, isDimmed: !modules.contains(module))
        case .module(let module):
            LargeTile(page: page, isDimmed: !modules.contains(module)) { ModuleTile(module: module) }
        }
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
    var isDimmed = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        Color.clear
            .overlay { content().opacity(isDimmed ? 0.4 : 1).accessibilityHidden(true) }
            .overlay(alignment: .bottomLeading) {
                Text(page.label).font(.system(size: 14.5, weight: .semibold))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .padding(.horizontal, 15).padding(.bottom, 11)
            }
            .clipped()
    }
}

/// Une ligne : l'icône, le nom et une valeur.
private struct WideTile: View {
    let page: SettingsPage
    var isDimmed = false
    private let bluetooth = BluetoothManager.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: page.icon).font(.system(size: 16, weight: .semibold)).frame(width: 24)
            Text(page.label).font(.system(size: 14, weight: .semibold)).lineLimit(1)
            Spacer(minLength: 0)
            if page == .module(.bluetooth), let level = bluetooth.devices.first?.level {
                Text(verbatim: "\(level) %").font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NotchTheme.secondary)
            }
        }
        .padding(.horizontal, 15)
        .opacity(isDimmed ? 0.45 : 1)
    }
}

private struct SmallTile: View {
    let page: SettingsPage
    var isDimmed = false

    private var label: LocalizedStringKey { page == .header ? "Battery" : page.label }

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: page.icon).font(.system(size: 15, weight: .semibold)).frame(height: 18)
            Text(label).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 6)
        .opacity(isDimmed ? 0.45 : 1)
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
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 14).frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(.black))
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct TabBarTile: View {
    let modules: [NotchViews]

    var body: some View {
        HStack(spacing: 7) {
            ForEach(modules.prefix(5)) { module in
                Image(systemName: module.icon).font(.system(size: 13, weight: .semibold)).frame(width: 20)
            }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .background(Capsule().fill(.black))
        .fixedSize()
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ModuleTile: View {
    let module: NotchViews

    var body: some View {
        switch module {
        case .music: MusicTile()
        case .weather: WeatherTile()
        case .timer, .stopwatch: TimerTile()
        case .calendar: CalendarTile()
        case .bluetooth, .shelf, .apps, .notes, .clipboard, .mac: EmptyView()
        }
    }
}

private extension View {
    func tileCorner() -> some View {
        padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct MusicTile: View {
    @ObservedObject private var music = MusicManager.shared

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(rgb: 0xA8503A), Color(rgb: 0x96304F), Color(rgb: 0x46317F)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            if music.hasTrack { MusicBackdrop() }
            Group {
                if music.hasTrack {
                    Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 46, height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                } else {
                    Image(systemName: "music.note").font(.system(size: 22, weight: .semibold))
                }
            }
            .tileCorner()
        }
    }
}

private struct WeatherTile: View {
    private let weather = WeatherManager.shared
    @Default(.weatherUnit) private var unit

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(rgb: 0x3E639C), Color(rgb: 0x7C9BB8)], startPoint: .top, endPoint: .bottom)
            HStack(alignment: .top) {
                if let report = weather.report {
                    Text(verbatim: unit.format(report.temperature)).font(.system(size: 32, weight: .bold))
                    Spacer()
                    Image(systemName: report.sky.symbol).symbolRenderingMode(.multicolor).font(.system(size: 20))
                } else {
                    Image(systemName: "cloud.sun.fill").symbolRenderingMode(.multicolor).font(.system(size: 26))
                }
            }
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .tileCorner()
        }
    }
}

private struct TimerTile: View {
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        Circle().stroke(NotchTheme.track, lineWidth: 5)
            .overlay {
                Circle().trim(from: 0, to: 0.68)
                    .stroke(NotchViews.timer.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 42, height: 42)
            .padding(2)
            .tileCorner()
    }
}

private struct CalendarTile: View {
    var body: some View {
        TimelineView(.everyMinute) { timeline in
            VStack(alignment: .leading, spacing: -2) {
                Text(timeline.date, format: .dateTime.weekday(.abbreviated)).textCase(.uppercase)
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(NotchTheme.negative)
                Text(timeline.date, format: .dateTime.day()).font(.system(size: 31, weight: .bold))
            }
        }
        .tileCorner()
    }
}
