//
//  WeatherPane.swift
//  MyNotch
//
//  La courbe des 24 prochaines heures. La souris remonte le temps ; le ciel la suit.
//

import Defaults
import SwiftUI

/// L'heure montrée, partagée par la courbe et le ciel dessiné derrière tout l'onglet.
@MainActor
@Observable
final class WeatherScrub {
    static let shared = WeatherScrub()
    /// Heures après maintenant ; nil : maintenant.
    var offset: Double?

    var date: Date { Date().addingTimeInterval((offset ?? 0) * 3600) }
}

struct WeatherPane: View {
    private let weather = WeatherManager.shared
    @Default(.weatherPlace) private var place
    @Environment(\.isNotchPreview) private var isPreview

    var body: some View {
        Group {
            if let report = weather.report ?? (isPreview ? .sample : nil) {
                WeatherContent(report: report)
            } else if weather.isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if place == nil {
                NotchEmptyPane(
                    icon: "location.slash",
                    message: weather.problem == .locationDenied
                        ? "Location not allowed: choose a city in settings" : "Choose a place for the weather",
                    actionTitle: "Choose"
                ) { SettingsWindowController.shared.showWindow(on: .weather) }
            } else {
                NotchEmptyPane(
                    icon: "wifi.exclamationmark", message: "Weather unavailable", actionTitle: "Try again"
                ) { Task { await weather.refresh() } }
            }
        }
        .task { await weather.refreshIfNeeded() }
    }
}

private struct WeatherContent: View {
    let report: WeatherReport
    private let scrub = WeatherScrub.shared

    @Default(.weatherUnit) private var unit
    @Default(.weatherPlace) private var place
    @Default(.showMinMax) private var showMinMax
    @Default(.showFeelsLike) private var showFeelsLike
    @Default(.showRain) private var showRain
    @Default(.showWind) private var showWind
    @Default(.showWeatherPlace) private var showPlace
    @Environment(\.notchScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                current
                Spacer(minLength: 16)
                VStack(alignment: .trailing, spacing: 2) {
                    if showPlace { Text(verbatim: placeName).fontWeight(.bold).foregroundStyle(.white).lineLimit(1) }
                    if showMinMax, let today = report.today {
                        Text(verbatim: "↓ \(unit.format(today.low))   ↑ \(unit.format(today.high))")
                    }
                }
                .font(.system(size: TextSize.body * scale).monospacedDigit())
                .foregroundStyle(.white.opacity(0.88))
                .padding(.top, 2)
            }
            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
            Spacer(minLength: 0)
            WeatherCurve(report: report).frame(height: 116 * scale)
        }
        .onDisappear { scrub.offset = nil }
    }

    private var placeName: String {
        let city = place?.name.components(separatedBy: ",").first ?? ""
        return city.isEmpty ? String(localized: "Current location") : city
    }

    private var current: some View {
        let date = scrub.date, sky = report.sky(at: date)
        let shown = scrub.offset == nil ? report.temperature : report.temperature(at: date)
        return HStack(spacing: 12 * scale) {
            WeatherIcon(sky: sky, size: 34 * scale).frame(width: 44 * scale)
            Text(verbatim: unit.format(shown))
                .font(.system(size: TextSize.hero * scale, weight: .bold).monospacedDigit())
                .tracking(-1.5)
                .frame(height: 44 * scale)
            VStack(alignment: .leading, spacing: 1) {
                Text(sky.label).font(.system(size: TextSize.title * scale, weight: .bold))
                Text(verbatim: detail(at: date))
                    .font(.system(size: TextSize.body * scale).monospacedDigit()).foregroundStyle(.white.opacity(0.88))
            }
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(at date: Date) -> String {
        guard scrub.offset == nil else {
            let time = date.formatted(date: .omitted, time: .shortened)
            return [time, String(localized: "Rain \(Int(report.rainRisk(at: date).rounded())) %")].joined(separator: ", ")
        }
        let parts = [
            showFeelsLike ? String(localized: "Feels like \(unit.format(report.feelsLike))") : nil,
            showRain ? report.rain().map { String(localized: "Rain \($0) %") } : nil,
            showWind ? String(localized: "Wind \(Int(report.wind.rounded())) km/h") : nil,
        ].compactMap { $0 }
        return parts.isEmpty ? String(localized: "Now") : parts.joined(separator: " · ")
    }
}

struct WeatherIcon: View {
    let sky: WeatherReport.Sky
    let size: CGFloat

    var body: some View {
        Image(systemName: sky.symbol)
            .symbolRenderingMode(.multicolor)
            .font(.system(size: size))
            .contentTransition(.symbolEffect(.replace))
            .accessibilityLabel(Text(sky.label))
    }
}

/// Température, pluie et heures sur 24 h.
private struct WeatherCurve: View {
    let report: WeatherReport
    private let scrub = WeatherScrub.shared
    @Environment(\.notchScale) private var scale

    private static let hours = 24.0

    private struct Geometry {
        let size: CGSize, start: Date, low: Double, high: Double
        var top: CGFloat { size.height * 0.33 }
        var bottom: CGFloat { size.height * 0.68 }
        var floor: CGFloat { size.height * 0.8 }

        func x(_ hour: Double) -> CGFloat { size.width * hour / WeatherCurve.hours }
        func y(_ temperature: Double) -> CGFloat {
            bottom - (temperature - low) / max(1, high - low) * (bottom - top)
        }
    }

    var body: some View {
        let start = Date()
        let samples = stride(from: 0, through: Self.hours, by: 0.5).map {
            report.temperature(at: start.addingTimeInterval($0 * 3600))
        }
        GeometryReader { geo in
            let shape = Geometry(
                size: geo.size, start: start, low: samples.min() ?? 0, high: samples.max() ?? 1)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in draw(context, shape, samples) }.accessibilityHidden(true)
                labels(shape).shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                cursor(shape)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    scrub.offset = min(max(point.x / geo.size.width, 0), 1) * Self.hours
                case .ended: scrub.offset = nil
                }
            }
        }
    }

    private func draw(_ context: GraphicsContext, _ shape: Geometry, _ samples: [Double]) {
        for hour in 0..<Int(Self.hours) {
            let risk = report.rainRisk(at: shape.start.addingTimeInterval((Double(hour) + 0.5) * 3600))
            guard risk > 25 else { continue }
            let height = risk / 100 * shape.size.height * 0.33
            let bar = CGRect(
                x: shape.x(Double(hour)) + 5, y: shape.floor - height, width: shape.x(1) - 10, height: height)
            context.fill(
                Path(roundedRect: bar, cornerRadius: Radius.tiny), with: .color(Color(rgb: 0x5AAEFF).opacity(0.18 + risk / 260)))
        }
        var line = Path()
        for (index, value) in samples.enumerated() {
            let point = CGPoint(x: shape.x(Double(index) / 2), y: shape.y(value))
            index == 0 ? line.move(to: point) : line.addLine(to: point)
        }
        var area = line
        area.addLine(to: CGPoint(x: shape.size.width, y: shape.floor))
        area.addLine(to: CGPoint(x: 0, y: shape.floor))
        context.fill(
            area,
            with: .linearGradient(
                Gradient(colors: [.white.opacity(0.3), .white.opacity(0)]), startPoint: CGPoint(x: 0, y: shape.top),
                endPoint: CGPoint(x: 0, y: shape.floor)))
        context.stroke(
            line,
            with: .linearGradient(
                Gradient(colors: [Color(rgb: 0xFFD166), Color(rgb: 0xFF9E6D), Color(rgb: 0x8DB8FF)]),
                startPoint: .zero, endPoint: CGPoint(x: shape.size.width, y: 0)),
            style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }

    /// Une icône et une heure toutes les trois heures, posées sur les heures pleines.
    private func labels(_ shape: Geometry) -> some View {
        let calendar = Calendar.current
        let next = calendar.nextDate(
            after: shape.start, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? shape.start
        let first = next.timeIntervalSince(shape.start) / 3600 + 1
        return ForEach(Array(stride(from: first, to: Self.hours - 0.8, by: 3)), id: \.self) { hour in
            let date = shape.start.addingTimeInterval(hour * 3600)
            WeatherIcon(sky: report.sky(at: date), size: 15 * scale)
                .position(x: shape.x(hour), y: shape.y(report.temperature(at: date)) - 17 * scale)
            Text(verbatim: date.formatted(.dateTime.hour()))
                .font(.system(size: TextSize.caption * scale).monospacedDigit()).foregroundStyle(.white.opacity(0.88))
                .fixedSize()
                .position(x: shape.x(hour), y: shape.size.height * 0.91)
        }
    }

    private func cursor(_ shape: Geometry) -> some View {
        let offset = scrub.offset ?? 0
        let y = shape.y(report.temperature(at: shape.start.addingTimeInterval(offset * 3600)))
        return ZStack(alignment: .top) {
            Capsule().fill(.white.opacity(scrub.offset == nil ? 0 : 0.5)).frame(width: 1.5, height: shape.floor)
            Circle().fill(.white).frame(width: 11, height: 11)
                .overlay(Circle().stroke(.black.opacity(0.3), lineWidth: 2.5).padding(-1.5))
                .offset(y: y - 5.5)
        }
        .frame(width: 16)
        .offset(x: shape.x(offset) - 8)
        .animation(.interactiveSpring(response: 0.16, dampingFraction: 0.9), value: offset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Icône et température dans l'encoche fermée, ou la pluie qui arrive.
struct WeatherSlot: View {
    let rainMinutes: Int?
    private let weather = WeatherManager.shared
    @Default(.weatherUnit) private var unit

    var body: some View {
        let report = weather.report ?? .sample
        HStack(spacing: 6) {
            if let rainMinutes {
                Image(systemName: "cloud.rain.fill").symbolRenderingMode(.multicolor)
                Text("In \(rainMinutes) min")
            } else {
                Image(systemName: report.sky.symbol).symbolRenderingMode(.multicolor)
                Text(verbatim: unit.format(report.temperature))
            }
        }
        .font(.system(size: TextSize.body, weight: .semibold).monospacedDigit())
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
