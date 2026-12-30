//
//  BatteryGlyph.swift
//  MyNotch
//
//  Le niveau de la batterie, écrit à côté de son dessin.
//

import SwiftUI

struct BatteryGlyph: View {
    let level: Int
    let isCharging: Bool
    let isLowPower: Bool
    var showsLevel = true
    var height: CGFloat = 13.5

    private var clamped: Int { min(max(level, 0), 100) }

    private var color: Color {
        if isCharging { return Color(rgb: 0x3DD068) }
        if isLowPower { return Color(rgb: 0xFFD426) }
        return clamped <= 20 ? Color(rgb: 0xFF5147) : .white
    }

    private var width: CGFloat { height * 1.9 }

    var body: some View {
        HStack(spacing: height * 0.37) {
            if showsLevel {
                Text(verbatim: "\(clamped) %")
                    .font(.system(size: height * 0.96, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NotchTheme.text)
                    .contentTransition(.numericText())
                    .fixedSize()
            }
            battery
        }
        .animation(.smooth, value: clamped)
        .accessibilityElement()
        .accessibilityLabel(Text("Battery"))
        .accessibilityValue(Text(verbatim: "\(clamped) %"))
    }

    private var battery: some View {
        HStack(spacing: height * 0.11) {
            ZStack(alignment: .leading) {
                Rectangle().fill(.white.opacity(0.22))
                Rectangle().fill(color).frame(width: width * CGFloat(clamped) / 100)
            }
            .frame(width: width, height: height)
            .overlay {
                if isCharging {
                    Image(systemName: "bolt.fill").font(.system(size: height * 0.62, weight: .bold))
                        .foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 1)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: height * 0.34, style: .continuous))
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                .fill(.white.opacity(0.4)).frame(width: height * 0.13, height: height * 0.37)
        }
    }
}
