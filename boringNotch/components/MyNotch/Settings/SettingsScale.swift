//
//  SettingsScale.swift
//  MyNotch
//
//  Les réglages grandissent avec leur fenêtre : textes, tuiles et boutons suivent la même échelle.
//  Les vraies tailles changent, pas l'image : un texte agrandi reste net et un bouton reste sous le pointeur.
//

import SwiftUI

enum SettingsScale {
    static let baseWindow = CGSize(width: 900, height: 720)
    static let minimumWindow = CGSize(width: 640, height: 520)
    static let maximum: CGFloat = 1.5
    /// Sous cette largeur, les pastilles passent sous leur titre et les boutons perdent leur texte.
    private static let narrowWidth: CGFloat = 760
    /// Par petits crans : redimensionner ne recalcule pas tous les textes à chaque image.
    private static let step: CGFloat = 0.05

    static func value(for window: CGSize) -> CGFloat {
        let fit = min(window.width / baseWindow.width, window.height / baseWindow.height)
        return min(maximum, max(1, (fit / step).rounded(.down) * step))
    }

    static func isNarrow(_ window: CGSize) -> Bool { window.width > 0 && window.width < narrowWidth }
}

private struct SettingsScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private struct SettingsNarrowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Vaut 1 partout ailleurs que dans la fenêtre de réglages.
    var settingsScale: CGFloat {
        get { self[SettingsScaleKey.self] }
        set { self[SettingsScaleKey.self] = newValue }
    }

    var isSettingsNarrow: Bool {
        get { self[SettingsNarrowKey.self] }
        set { self[SettingsNarrowKey.self] = newValue }
    }
}

extension View {
    func settingsScale(for window: CGSize) -> some View {
        environment(\.settingsScale, SettingsScale.value(for: window))
            .environment(\.isSettingsNarrow, SettingsScale.isNarrow(window))
    }

    /// Un contrôle de macOS (interrupteur, menu, curseur) : il n'a que quelques tailles, on l'agrandit donc en entier.
    func scaledControl() -> some View { modifier(ScaledControl()) }

    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular, isMonospaced: Bool = false) -> some View {
        modifier(ScaledFont(size: size, weight: weight, isMonospaced: isMonospaced))
    }

    func scaledPadding(_ edges: Edge.Set, _ length: CGFloat) -> some View {
        modifier(ScaledPadding(edges: edges, length: length))
    }

    func scaledFrame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(ScaledFrame(width: width, height: height, alignment: alignment))
    }

    func scaledFrame(
        minHeight: CGFloat? = nil, maxWidth: CGFloat? = nil, alignment: Alignment = .center
    ) -> some View {
        modifier(ScaledLimits(minHeight: minHeight, maxWidth: maxWidth, alignment: alignment))
    }

    /// Des pastilles à droite d'un titre ; en fenêtre étroite, sur toute la largeur.
    func chipColumn(_ width: CGFloat) -> some View { modifier(ChipColumn(width: width)) }
}

private struct ScaledControl: ViewModifier {
    @Environment(\.settingsScale) private var scale

    func body(content: Content) -> some View {
        EnlargedLayout(scale: scale) {
            content.environment(\.settingsScale, 1).fixedSize().scaleEffect(scale, anchor: .topLeading)
        }
    }

    /// Réserve la place du contrôle agrandi.
    private struct EnlargedLayout: Layout {
        let scale: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
            return CGSize(width: size.width * scale, height: size.height * scale)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: .unspecified)
        }
    }
}

private struct ScaledFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let isMonospaced: Bool
    @Environment(\.settingsScale) private var scale

    func body(content: Content) -> some View {
        let font = Font.system(size: size * scale, weight: weight)
        content.font(isMonospaced ? font.monospacedDigit() : font)
    }
}

private struct ScaledPadding: ViewModifier {
    let edges: Edge.Set
    let length: CGFloat
    @Environment(\.settingsScale) private var scale

    func body(content: Content) -> some View { content.padding(edges, length * scale) }
}

private struct ScaledFrame: ViewModifier {
    let width: CGFloat?
    let height: CGFloat?
    let alignment: Alignment
    @Environment(\.settingsScale) private var scale

    func body(content: Content) -> some View {
        content.frame(width: width.map { $0 * scale }, height: height.map { $0 * scale }, alignment: alignment)
    }
}

private struct ScaledLimits: ViewModifier {
    let minHeight: CGFloat?
    let maxWidth: CGFloat?
    let alignment: Alignment
    @Environment(\.settingsScale) private var scale

    func body(content: Content) -> some View {
        content.frame(
            maxWidth: maxWidth.map { $0 * scale }, minHeight: minHeight.map { $0 * scale }, alignment: alignment)
    }
}

private struct ChipColumn: ViewModifier {
    let width: CGFloat
    @Environment(\.settingsScale) private var scale
    @Environment(\.isSettingsNarrow) private var isNarrow

    func body(content: Content) -> some View {
        content.frame(maxWidth: isNarrow ? .infinity : width * scale, alignment: isNarrow ? .leading : .trailing)
    }
}
