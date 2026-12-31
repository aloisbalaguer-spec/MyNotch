//
//  ClosedNotchView.swift
//  MyNotch
//
//  L'encoche fermée : un élément au choix de chaque côté.
//

import Defaults
import SwiftUI

/// Place prise de chaque côté de l'encoche physique (identique à gauche et à droite,
/// sinon l'encoche ne serait plus centrée).
struct ClosedNotchLayout {
    let left: ClosedSlot
    let right: ClosedSlot
    let isMusicVisible: Bool
    let isTimerVisible: Bool
    let isWeatherVisible: Bool
    let shelfCount: Int
    /// Minutes avant la pluie, si elle arrive dans l'heure.
    var rainMinutes: Int?
    /// Un temps en cours et des fichiers en attente se montrent d'eux-mêmes.
    var isAutomatic = true
    var openTasks = 0
    let height: CGFloat

    static let spacing: CGFloat = 8
    /// Assez pour la batterie en charge, plus large.
    static let batteryWidth: CGFloat = 44
    static let batteryHeight: CGFloat = 14

    func isVisible(_ slot: ClosedSlot) -> Bool {
        switch slot {
        case .artwork, .visualizer: return isMusicVisible
        case .timer: return isTimerVisible
        case .weather: return isWeatherVisible
        case .shelf: return shelfCount > 0
        case .notes: return openTasks > 0
        case .battery, .mac: return true
        case .none: return false
        }
    }

    /// Ce qui est montré : les choix de l'utilisateur, sauf quand un temps tourne ou que rien
    /// d'autre ne cache l'étagère remplie.
    var slots: (left: ClosedSlot, right: ClosedSlot) {
        guard isAutomatic else { return (left, right) }
        if isTimerVisible { return (isMusicVisible ? .artwork : .timer, .timer) }
        if !isVisible(left), !isVisible(right), shelfCount > 0 { return (.shelf, .none) }
        return (left, right)
    }

    /// Le minuteur occupe les deux côtés : l'anneau à gauche, le temps à droite.
    var isTimerSplit: Bool { slots.left == .timer && slots.right == .timer }
    /// Des deux côtés : le processeur à gauche, le réseau à droite.
    var isMacSplit: Bool { slots.left == .mac && slots.right == .mac }

    private func width(_ slot: ClosedSlot) -> CGFloat {
        guard isVisible(slot) else { return 0 }
        switch slot {
        case .battery: return Self.batteryWidth
        case .timer: return isTimerSplit ? 52 : TimerSlot.width
        case .weather: return rainMinutes == nil ? 52 : 100
        case .shelf: return 58
        case .notes: return 86
        case .mac: return isMacSplit ? 88 : 58
        case .artwork, .visualizer, .none: return max(0, height - 12)
        }
    }

    var sideWidth: CGFloat { max(width(slots.left), width(slots.right)) }
    var isEmpty: Bool { sideWidth == 0 }
}

struct ClosedNotchView: View {
    let layout: ClosedNotchLayout
    let notchWidth: CGFloat

    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var batteryModel = BatteryStatusViewModel.shared
    @Default(.useMusicVisualizer) private var useMusicVisualizer
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        HStack(spacing: ClosedNotchLayout.spacing) {
            slot(layout.slots.left, isLeft: true).frame(width: layout.sideWidth, alignment: .leading)
            Color.clear.frame(width: notchWidth - cornerRadiusInsets.closed.top)
            slot(layout.slots.right, isLeft: false).frame(width: layout.sideWidth, alignment: .trailing)
        }
        .frame(height: layout.height)
    }

    @ViewBuilder
    private func slot(_ slot: ClosedSlot, isLeft: Bool) -> some View {
        let side = max(0, layout.height - 12)
        if layout.isVisible(slot) {
            switch slot {
            case .artwork:
                Image(nsImage: musicManager.albumArt)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.tiny))
            case .visualizer:
                Group {
                    if useMusicVisualizer {
                        NotchVisualizer()
                    } else {
                        LottieAnimationContainer()
                    }
                }
                .frame(width: side, height: side)
            case .timer:
                TimerSlot(part: layout.isTimerSplit ? (isLeft ? .ring : .time) : .both)
            case .weather:
                WeatherSlot(rainMinutes: layout.rainMinutes)
            case .battery:
                BatteryGlyph(
                    level: Int(batteryModel.levelBattery), isCharging: batteryModel.isCharging,
                    isLowPower: batteryModel.isInLowPowerMode, height: ClosedNotchLayout.batteryHeight)
            case .shelf:
                ShelfSlot(count: layout.shelfCount)
            case .notes:
                NotesSlot(count: layout.openTasks)
            case .mac:
                MacSlot(showsNetwork: layout.isMacSplit && !isLeft)
            case .none:
                EmptyView()
            }
        }
    }
}

/// Barres animées, dans la couleur du module Musique (sinon l'accent).
struct NotchVisualizer: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        Rectangle()
            .fill(NotchViews.music.accent)
            .frame(width: 16, height: 14)
            .mask { AudioSpectrumView(isPlaying: $musicManager.isPlaying).frame(width: 16, height: 14) }
            .accessibilityHidden(true)
    }
}
