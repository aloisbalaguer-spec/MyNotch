//
//  BonjourShape.swift
//  MyNotch
//
//  « bonjour » écrit d'un seul trait ; le point du j est posé à la fin.
//

import SwiftUI

/// Points de passage de la plume, reliés par une courbe de Catmull-Rom puis penchés.
private enum Bonjour {
    static let points: [(x: CGFloat, y: CGFloat)] = [
        (0, 98), (13, 72), (20, 36), (15, 18), (9, 36), (8, 74), (11, 94),
        (21, 100), (32, 90), (33, 73), (26, 64), (33, 70), (44, 68), (59, 62),
        (48, 68), (43, 82), (48, 96), (59, 100), (70, 92), (73, 78), (67, 65),
        (59, 62), (66, 70), (78, 69), (85, 64), (87, 76), (86, 99), (90, 78),
        (99, 63), (107, 68), (107, 86), (111, 98), (120, 94), (130, 76), (134, 63),
        (133, 100), (130, 130), (120, 145), (111, 135), (121, 117), (140, 98), (150, 76),
        (163, 62), (152, 68), (147, 82), (152, 96), (163, 100), (174, 92), (177, 78),
        (171, 65), (163, 62), (170, 70), (182, 69), (189, 64), (187, 84), (192, 98),
        (202, 97), (210, 80), (213, 64), (211, 84), (215, 98), (224, 94), (233, 74),
        (236, 60), (240, 68), (250, 66), (248, 84), (252, 98), (262, 96), (272, 84),
    ]
    static let dot = slanted(136, 44)

    static func slanted(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x + (100 - y) * 0.22, y: y) }

    static let line: Path = {
        let points = Bonjour.points.map { slanted($0.x, $0.y) }
        func point(_ index: Int) -> CGPoint { points[min(max(index, 0), points.count - 1)] }
        return Path { path in
            path.move(to: points[0])
            for index in 0..<(points.count - 1) {
                let (before, start, end, after) = (point(index - 1), point(index), point(index + 1), point(index + 2))
                path.addCurve(
                    to: end,
                    control1: CGPoint(x: start.x + (end.x - before.x) / 6, y: start.y + (end.y - before.y) / 6),
                    control2: CGPoint(x: end.x - (after.x - start.x) / 6, y: end.y - (after.y - start.y) / 6))
            }
        }
    }()

    /// Même cadrage pour le trait et le point.
    static func fit(_ rect: CGRect) -> CGAffineTransform {
        let box = line.boundingRect
        let scale = min(rect.width / box.width, rect.height / box.height)
        return CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -box.midX, y: -box.midY)
    }
}

struct BonjourShape: Shape {
    func path(in rect: CGRect) -> Path { Bonjour.line.applying(Bonjour.fit(rect)) }
}

struct BonjourDot: Shape {
    var radius: CGFloat = 3

    func path(in rect: CGRect) -> Path {
        let center = Bonjour.dot.applying(Bonjour.fit(rect))
        return Path(ellipseIn: CGRect(x: center.x, y: center.y, width: 0, height: 0).insetBy(dx: -radius, dy: -radius))
    }
}
