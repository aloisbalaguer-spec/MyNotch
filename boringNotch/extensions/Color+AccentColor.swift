//
//  Color+AccentColor.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-24.
//

import SwiftUI
import Defaults

/// La couleur d'accent de MyNotch, choisie dans les réglages.
extension Color {
    static var effectiveAccent: Color { Defaults[.notchAccent].color }
}

extension NSColor {
    static var effectiveAccent: NSColor { NSColor(Defaults[.notchAccent].color) }
}
