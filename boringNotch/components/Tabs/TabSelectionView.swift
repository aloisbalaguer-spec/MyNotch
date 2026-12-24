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
    let style: TabBarStyle
    let progress: PagerProgress
    @Binding var selection: NotchViews

    @State private var frames: [NotchViews: CGRect] = [:]
    private let space = "notchTabs"

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(Array(modules.enumerated()), id: \.element) { index, module in
                TabItem(
                    module: module, index: index, style: style, progress: progress, isTextOnly: isTextOnly
                ) {
                    selection = module
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: {
                    frames[module] = $0
                }
            }
        }
        .overlay(alignment: .topLeading) {
            let pill = TabPill(
                frames: modules.compactMap { frames[$0] }, modules: modules, style: style,
                progress: progress)
            ZStack(alignment: .topLeading) {
                pill
                if style != .bottom {
                    // Texte foncé découpé à la forme de la pastille : il suit le doigt au pixel près.
                    HStack(spacing: spacing) {
                        ForEach(modules) {
                            TabLabel(
                                module: $0, style: style, color: NotchTheme.onAccent, isTextOnly: isTextOnly)
                        }
                    }
                    .fixedSize()
                    .mask(alignment: .topLeading) { pill }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .coordinateSpace(name: space)
        .padding(style == .bottom ? 0 : 3)
        .background(Capsule().fill(style == .bottom ? .clear : NotchTheme.tile))
    }

    /// Au-delà de cinq onglets, les noms seuls tiennent dans le panneau compact.
    private var isTextOnly: Bool { style == .names && modules.count > 5 }

    private var spacing: CGFloat { style == .bottom ? 6 : 2 }
}

private struct TabLabel: View {
    let module: NotchViews
    let style: TabBarStyle
    let color: Color
    let isTextOnly: Bool

    var body: some View {
        HStack(spacing: 6) {
            if !isTextOnly {
                Image(systemName: module.icon)
                    .font(.system(size: style == .bottom ? 16 : 12, weight: .semibold))
            }
            if style == .names {
                Text(module.label).font(.system(size: 12, weight: .semibold)).fixedSize()
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, style == .names ? 11 : 0)
        .frame(width: style == .names ? nil : (style == .bottom ? 34 : 30))
        .frame(height: style == .icons ? 24 : (style == .names ? 26 : 28))
        .contentShape(Rectangle())
    }
}

private struct TabItem: View {
    let module: NotchViews
    let index: Int
    let style: TabBarStyle
    let progress: PagerProgress
    let isTextOnly: Bool
    let action: () -> Void

    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    private var isActive: Bool { progress.nearest == index }

    var body: some View {
        Button(action: action) {
            TabLabel(
                module: module, style: style,
                color: isActive && style == .bottom ? module.accent : NotchTheme.secondary,
                isTextOnly: isTextOnly)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.18), value: isActive)
        .accessibilityLabel(Text(module.label))
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help(Text(module.label))
    }
}

/// Seule vue redessinée à chaque image d'un geste.
private struct TabPill: View {
    let frames: [CGRect]
    let modules: [NotchViews]
    let style: TabBarStyle
    let progress: PagerProgress

    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        if !frames.isEmpty, frames.count == modules.count {
            let rect = PillGeometry.rect(at: progress.value, in: frames)
            RoundedRectangle(cornerRadius: style == .bottom ? 10 : rect.height / 2)
                .fill(modules[min(max(progress.nearest, 0), modules.count - 1)].accent)
                .opacity(style == .bottom ? 0.17 : 1)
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
