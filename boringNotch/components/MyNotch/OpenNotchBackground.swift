//
//  OpenNotchBackground.swift
//  MyNotch
//
//  Le fond de l'encoche ouverte : noir en haut, comme l'encoche physique, puis fondu dans le verre d'Apple.
//

import Defaults
import SwiftUI

extension Defaults.Keys {
    static let openNotchGlass = Key<Bool>("openNotchGlass", default: true)
    /// 1 : verre transparent ; 0 : verre dépoli, qui floute ce qui est derrière.
    static let openNotchClarity = Key<Double>("openNotchClarity", default: 1)
}

/// Dit si l'encoche ouverte est en verre : réglage, version de macOS et accessibilité.
struct OpenNotchGlass: DynamicProperty {
    @Default(.openNotchGlass) private var isWanted
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    static var isSupported: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }

    var isOn: Bool { isWanted && Self.isSupported && !reduceTransparency }
}

enum GlassMelt {
    /// Le noir est plein jusqu'à mi-hauteur : titres et boutons du haut restent sur du noir.
    private static let start = 0.5
    /// Couleur d'un décor (pochette, ciel) tout en bas : assez pour teinter, sans boucher le verre.
    private static let decorOpacity = 0.62

    /// Part de verre à une hauteur donnée, de 0 (en haut) à 1 (en bas). Plate aux deux bouts : aucune limite visible.
    static func amount(at height: Double) -> Double {
        let t = min(1, max(0, (height - start) / (1 - start)))
        return t * t * (3 - 2 * t)
    }

    /// Le noir qui s'efface vers le bas.
    static let black = gradient { 1 - $0 }
    /// Le masque d'un décor, qui apparaît vers le bas.
    static let decor = gradient { $0 * decorOpacity }

    private static func gradient(_ opacity: (Double) -> Double) -> LinearGradient {
        LinearGradient(
            stops: (0...24).map { step in
                let height = start + (1 - start) * Double(step) / 24
                return .init(color: .black.opacity(opacity(amount(at: height))), location: height)
            }, startPoint: .top, endPoint: .bottom)
    }
}

struct OpenNotchBackground: View {
    let shape: NotchShape
    /// Faux quand l'encoche est fermée ou montre autre chose que ses onglets.
    let isOpen: Bool
    private var glass = OpenNotchGlass()
    @Default(.openNotchClarity) private var clarity

    var body: some View {
        let isGlass = isOpen && glass.isOn
        ZStack {
            if isGlass {
                ZStack {
                    if #available(macOS 26, *) {
                        Color.clear.glassEffect(.clear.tint(.black.opacity(0.3)), in: shape)
                        if clarity < 1 {
                            Color.clear.glassEffect(.regular.tint(.black.opacity(0.35)), in: shape).opacity(1 - clarity)
                        }
                    }
                    GlassMelt.black
                }
                // Posé d'un coup, caché par le noir : le haut ne laisse jamais rien voir.
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
            // L'encoche s'ouvre noire puis fond dans le verre ; à la fermeture, elle redevient noire aussitôt.
            // Seule l'opacité suit ce rythme : la taille garde l'animation de l'encoche.
            Color.black.animation(isGlass ? .easeOut(duration: 0.4) : .easeOut(duration: 0.05)) {
                $0.opacity(isGlass ? 0 : 1)
            }
        }
    }
}
