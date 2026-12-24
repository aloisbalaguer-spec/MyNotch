//
//  WeatherPane.swift
//  MyNotch
//

import Defaults
import SwiftUI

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

    @Default(.weatherLayout) private var layout
    @Default(.weatherUnit) private var unit
    @Default(.weatherPlace) private var place
    @Default(.showMinMax) private var showMinMax
    @Default(.showFeelsLike) private var showFeelsLike
    @Default(.showRain) private var showRain
    @Default(.showWind) private var showWind
    @Default(.showWeatherPlace) private var showPlace
    @Environment(\.notchScale) private var scale

    private var hasDetails: Bool { showFeelsLike || showRain || showWind || showPlace }

    var body: some View {
        switch layout {
        case .details:
            HStack {
                current(58)
                Spacer(minLength: 16)
                VStack(alignment: .leading, spacing: 9 * scale) { details }
            }
            .frame(maxHeight: .infinity)
        case .hours, .days:
            VStack(alignment: .leading, spacing: 12 * scale) {
                HStack {
                    current(44)
                    Spacer(minLength: 16)
                    HStack(spacing: 19 * scale) { columns }
                }
                if hasDetails { HStack(spacing: 16 * scale) { details } }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func current(_ size: CGFloat) -> some View {
        HStack(spacing: 14 * scale) {
            Image(systemName: report.sky.symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: (size - 4) * scale))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: unit.format(report.temperature)).font(.system(size: size * scale, weight: .bold))
                HStack(spacing: 4) {
                    Text(report.sky.label)
                    if showMinMax, let today = report.today {
                        Text(verbatim: "· \(unit.format(today.low)) / \(unit.format(today.high))")
                    }
                }
                .font(.system(size: 13 * scale))
                .foregroundStyle(NotchTheme.secondary)
                .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var columns: some View {
        if layout == .hours {
            ForEach(report.nextHours(4), id: \.date) { hour in
                column(hour.date.formatted(.dateTime.hour()), hour.sky, unit.format(hour.temperature))
            }
        } else {
            ForEach(report.days.dropFirst().prefix(4), id: \.date) { day in
                column(
                    day.date.formatted(.dateTime.weekday(.abbreviated)).capitalized, day.sky,
                    unit.format(day.high), low: unit.format(day.low))
            }
        }
    }

    private func column(
        _ title: String, _ sky: WeatherReport.Sky, _ temperature: String, low: String? = nil
    ) -> some View {
        VStack(spacing: 7 * scale) {
            Text(verbatim: title).font(.system(size: 12 * scale)).foregroundStyle(NotchTheme.secondary)
            Image(systemName: sky.symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 18 * scale)).frame(height: 22 * scale)
                .accessibilityLabel(Text(sky.label))
            HStack(spacing: 4) {
                Text(verbatim: temperature).fontWeight(.bold)
                if let low { Text(verbatim: low).foregroundStyle(NotchTheme.secondary) }
            }
            .font(.system(size: 13 * scale))
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var details: some View {
        if showFeelsLike { detail("thermometer.medium", Text("Feels like \(unit.format(report.feelsLike))")) }
        if showRain, let rain = report.rain() { detail("drop.fill", Text("Rain \(rain) %")) }
        if showWind { detail("wind", Text("Wind \(Int(report.wind.rounded())) km/h")) }
        if showPlace {
            let city = place?.name.components(separatedBy: ",").first ?? ""
            detail("mappin", city.isEmpty ? Text("Current location") : Text(verbatim: city))
        }
    }

    private func detail(_ icon: String, _ text: Text) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12 * scale)).foregroundStyle(.tint).frame(width: 14)
            text.font(.system(size: 13 * scale)).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Icône et température dans l'encoche fermée.
struct WeatherSlot: View {
    private let weather = WeatherManager.shared
    @Default(.weatherUnit) private var unit
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        let report = weather.report ?? .sample
        HStack(spacing: 5) {
            Image(systemName: report.sky.symbol).foregroundStyle(NotchViews.weather.accent)
            Text(verbatim: unit.format(report.temperature))
        }
        .font(.system(size: 12, weight: .semibold))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
