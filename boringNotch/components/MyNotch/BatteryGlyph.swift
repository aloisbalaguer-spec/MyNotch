//
//  BatteryGlyph.swift
//  MyNotch
//
//  La batterie pleine, avec son niveau écrit dedans.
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

    private var width: CGFloat { height * (isCharging && showsLevel ? 2.6 : 2.05) }

    var body: some View {
        HStack(spacing: height * 0.11) {
            ZStack {
                // La partie vide : même couleur, assombrie.
                Rectangle().fill(color.opacity(0.32))
                Rectangle().fill(color).mask(alignment: .leading) { filled }
                content.foregroundStyle(.white)
                // Foncé là où la batterie est pleine : lisible des deux côtés.
                content.foregroundStyle(.black).mask(alignment: .leading) { filled }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: height * 0.34, style: .continuous))
            UnevenRoundedRectangle(bottomTrailingRadius: 2, topTrailingRadius: 2)
                .fill(.white.opacity(0.4)).frame(width: height * 0.13, height: height * 0.37)
        }
        .animation(.smooth, value: clamped)
        .accessibilityElement()
        .accessibilityLabel(Text("Battery"))
        .accessibilityValue(Text(verbatim: "\(clamped) %"))
    }

    private var filled: some View { Rectangle().frame(width: width * CGFloat(clamped) / 100) }

    private var content: some View {
        HStack(spacing: 1) {
            if showsLevel { Text(verbatim: "\(clamped)").contentTransition(.numericText()) }
            if isCharging { Image(systemName: "bolt.fill").font(.system(size: height * 0.55, weight: .bold)) }
        }
        .font(.system(size: height * 0.76, weight: .bold).monospacedDigit())
        .fixedSize()
    }
}
