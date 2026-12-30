//
//  SnapLayout.swift
//  MyNotch
//
//  Les dispositions de fenêtres et leur géométrie, sans affichage : facile à vérifier.
//

import Defaults
import SwiftUI

extension Defaults.Keys {
    static let snapWindows = Key<Bool>("snapWindows", default: true)
    /// Espace entre deux fenêtres et avec les bords de l'écran, en points.
    static let snapGap = Key<Double>("snapGap", default: 5)
    static let snapSuggests = Key<Bool>("snapSuggests", default: true)
    /// L'autorisation n'est expliquée qu'une fois ; ensuite elle se donne dans les réglages.
    static let snapExplained = Key<Bool>("snapExplained", default: false)
}

enum SnapLayout: String, CaseIterable, Identifiable {
    case halves, topBottom, wideLeft, wideRight, thirds, quarters
    case oneTwo, twoOne, wideCenter, topTwo, centered, full

    var id: String { rawValue }

    /// En fractions de l'écran, depuis le coin en haut à gauche.
    var zones: [CGRect] {
        let third = 1.0 / 3
        func zone(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(x: x, y: y, width: width, height: height)
        }
        switch self {
        case .halves: return [zone(0, 0, 0.5, 1), zone(0.5, 0, 0.5, 1)]
        case .topBottom: return [zone(0, 0, 1, 0.5), zone(0, 0.5, 1, 0.5)]
        case .wideLeft: return [zone(0, 0, 2 * third, 1), zone(2 * third, 0, third, 1)]
        case .wideRight: return [zone(0, 0, third, 1), zone(third, 0, 2 * third, 1)]
        case .thirds: return (0..<3).map { zone(Double($0) * third, 0, third, 1) }
        case .quarters: return [zone(0, 0, 0.5, 0.5), zone(0.5, 0, 0.5, 0.5), zone(0, 0.5, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)]
        case .oneTwo: return [zone(0, 0, 0.5, 1), zone(0.5, 0, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)]
        case .twoOne: return [zone(0, 0, 0.5, 0.5), zone(0, 0.5, 0.5, 0.5), zone(0.5, 0, 0.5, 1)]
        case .wideCenter: return [zone(0, 0, 0.22, 1), zone(0.22, 0, 0.56, 1), zone(0.78, 0, 0.22, 1)]
        case .topTwo: return [zone(0, 0, 1, 0.5), zone(0, 0.5, 0.5, 0.5), zone(0.5, 0.5, 0.5, 0.5)]
        case .centered: return [zone(0.15, 0.08, 0.7, 0.84)]
        case .full: return [zone(0, 0, 1, 1)]
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .halves: return "Halves"
        case .topBottom: return "Top and bottom"
        case .wideLeft: return "Wide on the left"
        case .wideRight: return "Wide on the right"
        case .thirds: return "Three thirds"
        case .quarters: return "Quarters"
        case .oneTwo: return "One and two"
        case .twoOne: return "Two and one"
        case .wideCenter: return "Wide center"
        case .topTwo: return "Top and two"
        case .centered: return "Centered"
        case .full: return "Everything"
        }
    }

    /// Une zone dans `area`, avec le même écart partout. Origine en haut à gauche.
    func frame(of zone: Int, in area: CGRect, gap: CGFloat) -> CGRect {
        let part = zones[zone]
        let width = max(0, area.width - gap), height = max(0, area.height - gap)
        return CGRect(
            x: area.minX + gap + part.minX * width, y: area.minY + gap + part.minY * height,
            width: max(0, part.width * width - gap), height: max(0, part.height * height - gap))
    }
}

struct SnapTarget: Equatable {
    let layout: SnapLayout
    let zone: Int
}

/// Place des miniatures dans l'encoche ouverte. Origine en haut à gauche du panneau.
struct SnapPalette {
    static let columns = 6
    static let zoneGap: CGFloat = 3
    private static let spacing: CGFloat = 14
    private static let margin: CGFloat = 18

    let width: CGFloat
    let headerHeight: CGFloat
    let scale: CGFloat

    func frame(_ index: Int) -> CGRect {
        let rows = CGFloat((SnapLayout.allCases.count + Self.columns - 1) / Self.columns), columns = CGFloat(Self.columns)
        let top = headerHeight + 8 * scale, height = NotchMetrics.paneHeight * scale
        let cell = CGSize(
            width: (width - 2 * Self.margin - (columns - 1) * Self.spacing) / columns,
            height: (height - (rows - 1) * Self.spacing) / rows)
        let size = CGSize(width: cell.width, height: min(cell.height, cell.width * 0.7))
        let row = CGFloat(index / Self.columns), column = CGFloat(index % Self.columns)
        let used = rows * size.height + (rows - 1) * Self.spacing
        return CGRect(
            x: Self.margin + column * (cell.width + Self.spacing),
            y: top + (height - used) / 2 + row * (size.height + Self.spacing), width: size.width, height: size.height)
    }

    /// Entre deux miniatures, la plus proche répond : aucun trou sous la souris.
    func target(at point: CGPoint) -> SnapTarget? {
        for (index, layout) in SnapLayout.allCases.enumerated() {
            let frame = frame(index)
            guard frame.insetBy(dx: -Self.spacing / 2, dy: -Self.spacing / 2).contains(point) else { continue }
            let zones = layout.zones.indices.map { layout.frame(of: $0, in: frame, gap: Self.zoneGap) }
            let nearest = zones.indices.min { Self.distance(point, zones[$0]) < Self.distance(point, zones[$1]) }
            return nearest.map { SnapTarget(layout: layout, zone: $0) }
        }
        return nil
    }

    private static func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        hypot(max(rect.minX - point.x, 0, point.x - rect.maxX), max(rect.minY - point.y, 0, point.y - rect.maxY))
    }
}
