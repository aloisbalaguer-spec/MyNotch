//
//  BatteryGlyph.swift
//  MyNotch
//
//  La batterie, avec son niveau écrit dedans en blanc.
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

    /// Adoucie sous le chiffre, qui reste blanc et lisible partout ; franche quand il est masqué.
    private var fill: Color {
        guard showsLevel else { return color }
        return color.opacity(color == .white ? 0.42 : 0.62)
    }

    private var width: CGFloat { height * (isCharging && showsLevel ? 2.6 : 2.05) }

    var body: some View {
        HStack(spacing: height * 0.11) {
            ZStack(alignment: .leading) {
                // Invisible sur l'encoche noire ; sur le verre, garde le chiffre lisible.
                Rectangle().fill(.black.opacity(showsLevel ? 0.55 : 0))
                Rectangle().fill(.white.opacity(showsLevel ? 0.16 : 0.22))
                Rectangle().fill(fill).frame(width: width * CGFloat(clamped) / 100)
            }
            .frame(width: width, height: height)
            .overlay { content }
            .clipShape(RoundedRectangle(cornerRadius: height * 0.34, style: .continuous))
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                .fill(.white.opacity(0.4)).frame(width: height * 0.13, height: height * 0.37)
        }
        .animation(.smooth, value: clamped)
        .accessibilityElement()
        .accessibilityLabel(Text("Battery"))
        .accessibilityValue(Text(verbatim: "\(clamped) %"))
    }

    private var content: some View {
        HStack(spacing: 1) {
            if showsLevel { Text(verbatim: "\(clamped)").contentTransition(.numericText()) }
            if isCharging {
                Image(systemName: "bolt.fill").font(.system(size: height * (showsLevel ? 0.55 : 0.62), weight: .bold))
            }
        }
        .font(.system(size: height * 0.76, weight: .bold).monospacedDigit())
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.45), radius: 0.8)
        .fixedSize()
    }
}
