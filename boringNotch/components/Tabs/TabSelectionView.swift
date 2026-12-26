//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//  Refait pour MyNotch : pastille liée à la position réelle du défilement.
//

import Defaults
import SwiftUI

struct TabSelectionView: View {
    let modules: [NotchViews]
    let progress: PagerProgress
    let cellWidth: CGFloat
    @Binding var selection: NotchViews

    @State private var frames: [NotchViews: CGRect] = [:]
    private let space = "notchTabs"

    /// Beaucoup d'onglets : ils se serrent pour ne pas passer sous l'encoche physique.
    static func cellWidth(count: Int, room: CGFloat) -> CGFloat {
        min(30, max(15, (room - 6) / CGFloat(max(1, count)) - 2))
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(modules.enumerated()), id: \.element) { index, module in
                TabItem(module: module, index: index, width: cellWidth, progress: progress) { selection = module }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: {
                        frames[module] = $0
                    }
            }
        }
        .overlay(alignment: .topLeading) {
            let pill = TabPill(frames: modules.compactMap { frames[$0] }, modules: modules, progress: progress)
            ZStack(alignment: .topLeading) {
                pill
                // Icône foncée découpée à la forme de la pastille : elle suit le doigt au pixel près.
                HStack(spacing: 2) {
                    ForEach(modules) { TabLabel(module: $0, width: cellWidth, color: NotchTheme.onAccent) }
                }
                .fixedSize()
                .mask(alignment: .topLeading) { pill }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .coordinateSpace(name: space)
        .padding(3)
        .background(Capsule().fill(NotchTheme.tile))
    }
}

private struct TabLabel: View {
    let module: NotchViews
    let width: CGFloat
    let color: Color

    var body: some View {
        Image(systemName: module.icon)
            .font(.system(size: width < 20 ? 10 : 12, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: width, height: 24)
            .contentShape(Rectangle())
    }
}

private struct TabItem: View {
    let module: NotchViews
    let index: Int
    let width: CGFloat
    let progress: PagerProgress
    let action: () -> Void

    var body: some View {
        Button(action: action) { TabLabel(module: module, width: width, color: NotchTheme.secondary) }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(module.label))
            .accessibilityAddTraits(progress.nearest == index ? .isSelected : [])
            .help(Text(module.label))
    }
}

/// Seule vue redessinée à chaque image d'un geste.
private struct TabPill: View {
    let frames: [CGRect]
    let modules: [NotchViews]
    let progress: PagerProgress

    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        if !frames.isEmpty, frames.count == modules.count {
            let rect = PillGeometry.rect(at: progress.value, in: frames)
            Capsule()
                .fill(modules[min(max(progress.nearest, 0), modules.count - 1)].accent)
                .animation(.easeOut(duration: 0.18), value: progress.nearest)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
        }
    }
}

/// Place d'une pastille entre deux éléments d'une barre.
enum PillGeometry {
    static func rect(at value: CGFloat, in frames: [CGRect]) -> CGRect {
        let clamped = min(max(value, 0), CGFloat(frames.count - 1))
        let lower = Int(clamped)
        let from = frames[lower], to = frames[min(lower + 1, frames.count - 1)]
        let t = clamped - CGFloat(lower)
        return CGRect(
            x: from.minX + (to.minX - from.minX) * t, y: from.minY,
            width: from.width + (to.width - from.width) * t, height: from.height)
    }
}
