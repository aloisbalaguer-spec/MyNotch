//
//  LivingSky.swift
//  MyNotch
//
//  Le ciel derrière l'onglet Météo : couleurs de l'heure, soleil, étoiles, nuages, pluie, neige
//  et éclairs. Dessiné seulement quand l'onglet est sous les yeux.
//

import Defaults
import SwiftUI

struct WeatherBackdrop: View {
    /// L'onglet est affiché : le ciel peut bouger.
    let isActive: Bool
    private let weather = WeatherManager.shared
    private let scrub = WeatherScrub.shared
    @Default(.livingSky) private var livingSky
    @Environment(\.isNotchPreview) private var isPreview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let report = weather.report ?? (isPreview ? .sample : nil) {
            let moves = isActive && livingSky && !reduceMotion
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moves)) { timeline in
                let scene = SkyScene(report: report, date: scrub.date)
                Canvas(opaque: true) { context, size in
                    scene.draw(
                        in: &context, size: size, time: moves ? timeline.date.timeIntervalSinceReferenceDate : 0,
                        isAlive: livingSky)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct SkyScene {
    enum Weather { case dry, rain, snow, storm }

    let hour: Double
    /// Couverture, 0 (dégagé) à 1 (couvert).
    let cover: Double
    let weather: Weather
    let sunrise: Double
    let sunset: Double

    init(report: WeatherReport, date: Date) {
        let calendar = Calendar.current
        func hours(_ date: Date) -> Double {
            Double(calendar.component(.hour, from: date)) + Double(calendar.component(.minute, from: date)) / 60
        }
        hour = hours(date)
        let day = report.days.first { calendar.isDate($0.date, inSameDayAs: date) } ?? report.today
        sunrise = day?.sunrise.map(hours) ?? 7
        sunset = day?.sunset.map(hours) ?? 19
        switch report.sky(at: date).code {
        case 0: (weather, cover) = (.dry, 0)
        case 1: (weather, cover) = (.dry, 0.15)
        case 2: (weather, cover) = (.dry, 0.35)
        case 51...67, 80...82: (weather, cover) = (.rain, 0.85)
        case 71...77, 85, 86: (weather, cover) = (.snow, 0.85)
        case 95...99: (weather, cover) = (.storm, 1)
        default: (weather, cover) = (.dry, 0.8)
        }
    }

    private var isDay: Bool { hour > sunrise && hour < sunset }

    // MARK: Couleurs

    private struct Tint {
        let r: Double, g: Double, b: Double
        init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }
        init(_ rgb: UInt32) {
            self.init(Double(rgb >> 16 & 255) / 255, Double(rgb >> 8 & 255) / 255, Double(rgb & 255) / 255)
        }
        func mix(_ other: Tint, _ t: Double) -> Tint {
            Tint(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
        }
        func color(_ opacity: Double = 1) -> Color { Color(red: r, green: g, blue: b, opacity: opacity) }
    }

    /// Haut et bas du ciel, placés par rapport au lever et au coucher du jour.
    private var palette: (top: Tint, bottom: Tint) {
        let night = (Tint(0x070B1E), Tint(0x16224A))
        let keys: [(Double, Tint, Tint)] = [
            (0, night.0, night.1), (sunrise - 1.4, Tint(0x101638), Tint(0x3A3A72)),
            (sunrise, Tint(0x2B3C7A), Tint(0xF08A6B)), (sunrise + 1.6, Tint(0x2D66B4), Tint(0x9CC9F2)),
            ((sunrise + sunset) / 2, Tint(0x1E62BE), Tint(0x74B6F2)), (sunset - 1.8, Tint(0x2A62B0), Tint(0xA9C4E6)),
            (sunset, Tint(0x39407F), Tint(0xFF8F5E)), (sunset + 1.2, Tint(0x141B44), Tint(0x5B3E78)),
            (sunset + 2.6, night.0, night.1), (30, night.0, night.1),
        ]
        guard let next = keys.firstIndex(where: { $0.0 > hour }), next > 0 else { return night }
        let a = keys[next - 1], b = keys[next], t = (hour - a.0) / max(0.01, b.0 - a.0)
        let gray: (Tint, Tint)
        switch weather {
        case .rain: gray = (Tint(0x26344A), Tint(0x5C708A))
        case .storm: gray = (Tint(0x1A1A30), Tint(0x4A4468))
        case .snow: gray = (Tint(0x384862), Tint(0x7A8CA8))
        case .dry: gray = (Tint(0x3C465A), Tint(0x788296))
        }
        let light = isDay ? 1 : 0.35, amount = max(0, cover - 0.35) / 0.65 * 0.88
        return (
            a.1.mix(b.1, t).mix(Tint(0x080A14).mix(gray.0, light), amount),
            a.2.mix(b.2, t).mix(Tint(0x141A2C).mix(gray.1, light), amount)
        )
    }

    // MARK: Dessin

    private struct Grain { let x: Double, y: Double, z: Double }

    /// Toujours les mêmes places d'une image à l'autre.
    private static let grains: [Grain] = (0..<150).map { index in
        func noise(_ seed: Int) -> Double {
            let value = sin(Double(seed) * 127.1 + 7) * 43758.5453
            return value - value.rounded(.down)
        }
        return Grain(x: noise(index), y: noise(index + 300), z: noise(index + 600))
    }

    func draw(in context: inout GraphicsContext, size: CGSize, time: Double, isAlive: Bool) {
        let (top, bottom) = palette
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: [top.color(), bottom.color()]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        stars(&context, size, time, isAlive)
        sun(&context, size, time, isAlive)
        clouds(&context, size, time, bottom)
        // Un voile, pour que le blanc reste lisible en plein jour.
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(isDay ? 0.16 : 0)))
        guard isAlive else { return }
        switch weather {
        case .dry: break
        case .rain: rain(&context, size, time, slant: 0.14, count: 110)
        case .storm:
            rain(&context, size, time, slant: 0.34, count: 150)
            lightning(&context, size, time)
        case .snow: snow(&context, size, time)
        }
    }

    private func stars(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ isAlive: Bool) {
        let dusk = min(1, max(0, hour < sunrise ? (sunrise - hour) / 1.5 : (hour - sunset) / 1.5))
        let amount = dusk * max(0, 1 - cover)
        guard amount > 0 else { return }
        for (index, grain) in Self.grains.prefix(90).enumerated() {
            let twinkle = isAlive ? 0.35 + 0.65 * abs(sin(time * (0.4 + grain.z) + Double(index))) : 0.6
            let radius = 0.5 + grain.z * 1.1
            dot(
                &context, x: grain.x * size.width, y: grain.y * size.height * 0.95, radius: radius,
                .white.opacity(amount * twinkle * (0.3 + grain.z * 0.7)))
        }
    }

    private func sun(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ isAlive: Bool) {
        let progress = (hour - sunrise) / max(1, sunset - sunrise), force = max(0, 1 - cover * 1.15)
        guard progress > -0.05, progress < 1.05, force > 0 else { return }
        let center = CGPoint(
            x: size.width * (0.12 + 0.76 * progress),
            y: size.height * (1.02 - 0.72 * sin(.pi * min(1, max(0, progress)))))
        let radius = 150 + (isAlive ? sin(time * 0.8) * 8 : 0)
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: Color(rgb: 0xFFF4CC).opacity(0.95 * force), location: 0),
                    .init(color: Color(rgb: 0xFFE28C).opacity(0.6 * force), location: 0.1),
                    .init(color: Color(rgb: 0xFFC86E).opacity(0), location: 1),
                ]), center: center, startRadius: 4, endRadius: radius))
        guard isAlive else { return }
        var rays = context
        rays.blendMode = .plusLighter
        rays.addFilter(.blur(radius: 14))
        rays.translateBy(x: center.x, y: center.y)
        rays.rotate(by: .radians(time * 0.03))
        for _ in 0..<9 {
            rays.rotate(by: .degrees(40))
            var ray = Path()
            ray.move(to: .zero)
            ray.addLine(to: CGPoint(x: 430, y: -34))
            ray.addLine(to: CGPoint(x: 430, y: 34))
            rays.fill(
                ray,
                with: .linearGradient(
                    Gradient(colors: [Color(rgb: 0xFFECAA).opacity(0.13 * force), Color(rgb: 0xFFECAA).opacity(0)]),
                    startPoint: .zero, endPoint: CGPoint(x: 420, y: 0)))
        }
    }

    private func clouds(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ bottom: Tint) {
        let amount = max(cover, 0.1)
        let white = bottom.mix(isDay ? Tint(1, 1, 1) : Tint(0x7886B0), weather == .storm ? 0.12 : 0.42)
        for grain in Self.grains[20..<27] {
            let width = 230 + grain.z * 220
            let span = size.width + width * 1.6
            let x = (grain.x * size.width * 1.6 + time * (5 + grain.y * 9)).truncatingRemainder(dividingBy: span) - width * 0.8
            var layer = context
            layer.translateBy(x: x, y: size.height * (0.12 + grain.y * 0.6))
            layer.scaleBy(x: 1, y: 0.34)
            let radius = width * 0.62
            layer.fill(
                Path(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)),
                with: .radialGradient(
                    Gradient(colors: [white.color(amount * 0.55), white.color(amount * 0.28), white.color(0)]),
                    center: .zero, startRadius: 0, endRadius: radius))
        }
    }

    private func rain(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, slant: Double, count: Int) {
        for grain in Self.grains.prefix(count) {
            let depth = 0.45 + grain.z * 0.75, length = 9 + depth * 13
            let y = (grain.y * size.height * 1.3 + time * (300 + depth * 330))
                .truncatingRemainder(dividingBy: size.height + 60) - 30
            var x = (grain.x * size.width * 1.2 - (y + 30) * slant).truncatingRemainder(dividingBy: size.width)
            if x < 0 { x += size.width }
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x - length * slant, y: y + length))
            context.stroke(
                drop, with: .color(Color(rgb: 0xC8E1FF).opacity(cover * (0.12 + grain.z * 0.34))),
                style: StrokeStyle(lineWidth: depth * 1.3, lineCap: .round))
        }
    }

    private func snow(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        for (index, grain) in Self.grains.enumerated() {
            let depth = 0.4 + grain.z
            let y = (grain.y * size.height + time * (16 + depth * 22)).truncatingRemainder(dividingBy: size.height + 8) - 4
            let x = (grain.x * size.width + sin(time * 0.7 + Double(index)) * 10 * depth + time * 6)
                .truncatingRemainder(dividingBy: size.width)
            dot(&context, x: x, y: y, radius: depth * 1.7, .white.opacity(cover * (0.35 + grain.z * 0.6)))
        }
    }

    /// Un éclair bref toutes les 6,5 s environ : une lueur, sans clignotement rapide.
    private func lightning(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double) {
        let phase = time.truncatingRemainder(dividingBy: 6.5)
        guard phase < 0.7 else { return }
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .color(Color(rgb: 0xD6D6FF).opacity(0.34 * (1 - phase / 0.7))))
        guard phase < 0.26 else { return }
        let turn = Int(time / 6.5)
        var bolt = Path(), point = CGPoint(x: size.width * (0.35 + 0.5 * abs(sin(Double(turn) * 3.7))), y: 0)
        bolt.move(to: point)
        for step in 0..<7 {
            point = CGPoint(
                x: point.x + (Self.grains[(turn &* 7 + step) % 150].x - 0.45) * 44, y: point.y + size.height * 0.13)
            bolt.addLine(to: point)
        }
        context.stroke(bolt, with: .color(.white.opacity(0.9 - phase * 2)), lineWidth: 2)
    }

    private func dot(_ context: inout GraphicsContext, x: Double, y: Double, radius: Double, _ color: Color) {
        context.fill(
            Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), with: .color(color))
    }
}
