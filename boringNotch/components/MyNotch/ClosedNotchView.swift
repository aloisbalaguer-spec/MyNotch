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
    let height: CGFloat

    static let spacing: CGFloat = 8

    func isVisible(_ slot: ClosedSlot) -> Bool {
        switch slot {
        case .artwork, .visualizer: return isMusicVisible
        case .timer: return isTimerVisible
        case .weather: return isWeatherVisible
        case .battery: return true
        case .none: return false
        }
    }

    private func width(_ slot: ClosedSlot) -> CGFloat {
        guard isVisible(slot) else { return 0 }
        switch slot {
        case .battery: return 38
        case .timer: return 62
        case .weather: return 44
        case .artwork, .visualizer, .none: return max(0, height - 12)
        }
    }

    var sideWidth: CGFloat { max(width(left), width(right)) }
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
            slot(layout.left).frame(width: layout.sideWidth, alignment: .leading)
            Color.clear.frame(width: notchWidth - cornerRadiusInsets.closed.top)
            slot(layout.right).frame(width: layout.sideWidth, alignment: .trailing)
        }
        .frame(height: layout.height)
    }

    @ViewBuilder
    private func slot(_ slot: ClosedSlot) -> some View {
        let side = max(0, layout.height - 12)
        if layout.isVisible(slot) {
            switch slot {
            case .artwork:
                Image(nsImage: musicManager.albumArt)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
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
                TimerSlot()
            case .weather:
                WeatherSlot()
            case .battery:
                Text(verbatim: "\(Int(batteryModel.levelBattery)) %")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(batteryModel.isCharging ? NotchTheme.positive : NotchTheme.text)
                    .fixedSize()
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
