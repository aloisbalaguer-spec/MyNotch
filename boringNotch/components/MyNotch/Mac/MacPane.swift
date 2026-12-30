//
//  MacPane.swift
//  MyNotch
//
//  Courbe : une seule mesure en très grand, sa courbe remplit le panneau.
//

import Defaults
import SwiftUI

struct MacPane: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Environment(\.notchScale) private var scale
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.macMetric) private var metric
    @State private var viewer = UUID().uuidString

    private let monitor = MacMonitor.shared
    private var isWatching: Bool { !isPreview && coordinator.currentView == .mac }
    private var samples: [MacSample] { isPreview ? MacMonitor.example : monitor.samples }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                if let sample = samples.last { value(sample) }
                Spacer(minLength: 12)
                HStack(spacing: 6 * scale) { ForEach(MacMetric.allCases) { pill($0) } }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 2 * scale)
        .padding(.horizontal, 6 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear(perform: update)
        .onChange(of: isWatching) { update() }
        .onDisappear { monitor.leave(viewer) }
    }

    private func update() { isWatching ? monitor.watch(viewer, every: 0.75) : monitor.leave(viewer) }

    private func value(_ sample: MacSample) -> some View {
        let parts = MacFormat.parts(metric, sample)
        return VStack(alignment: .leading, spacing: 2 * scale) {
            HStack(alignment: .firstTextBaseline, spacing: 5 * scale) {
                Text(verbatim: parts.number).font(.system(size: TextSize.hero * scale, weight: .bold).monospacedDigit())
                    .contentTransition(.numericText())
                Text(verbatim: parts.unit).font(.system(size: TextSize.large * scale, weight: .bold)).opacity(0.7)
            }
            .frame(height: 56 * scale)
            Text(verbatim: MacFormat.detail(metric, sample)).font(.system(size: TextSize.body * scale)).foregroundStyle(NotchTheme.secondary)
        }
        .animation(.easeOut(duration: 0.3), value: parts.number)
        .shadow(color: .black.opacity(0.6), radius: 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(metric.label))
        .accessibilityValue(Text(verbatim: parts.number + " " + parts.unit))
    }

    private func pill(_ option: MacMetric) -> some View {
        let isOn = option == metric
        return Button { withAnimation(NotchTheme.openAnimation) { metric = option } } label: {
            Text(option.label).font(.system(size: TextSize.body * scale, weight: .semibold))
                .foregroundStyle(isOn ? NotchTheme.onAccent : NotchTheme.text)
                .padding(.horizontal, 12 * scale).padding(.vertical, 6 * scale)
                .background(Capsule().fill(isOn ? option.tint : NotchTheme.track))
                .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension MacMetric {
    /// La couleur choisie pour l'onglet, sinon une par mesure.
    var tint: Color { Defaults[.moduleAccents][NotchViews.mac.rawValue]?.color ?? color }

    func level(_ sample: MacSample, peak: Double) -> Double {
        switch self {
        case .processor: return sample.processor
        case .memory: return sample.memory
        case .network: return sample.received / peak
        }
    }
}

enum MacFormat {
    static func rate(_ bytes: Double) -> (number: String, unit: String) {
        let isMega = bytes >= 999_500
        let value = bytes / (isMega ? 1_000_000 : 1000)
        let number = value.formatted(.number.precision(.fractionLength(isMega && value < 10 ? 1 : 0)))
        return (number, isMega ? String(localized: "MB/s") : String(localized: "KB/s"))
    }

    static func parts(_ metric: MacMetric, _ sample: MacSample) -> (number: String, unit: String) {
        switch metric {
        case .processor: return ("\(Int((sample.processor * 100).rounded()))", "%")
        case .memory: return ("\(Int((sample.memory * 100).rounded()))", "%")
        case .network: return rate(sample.received)
        }
    }

    static func detail(_ metric: MacMetric, _ sample: MacSample) -> String {
        switch metric {
        case .processor: return String(localized: "\(MacMonitor.cores) cores")
        case .memory:
            let total = Double(MacMonitor.totalMemory) / 1_073_741_824
            let used = (sample.memory * total).formatted(.number.precision(.fractionLength(1)))
            return String(localized: "\(used) of \(Int(total.rounded())) GB")
        case .network:
            let sent = rate(sample.sent)
            return String(localized: "Sending \(sent.number + " " + sent.unit)")
        }
    }
}

/// La courbe, d'un bord à l'autre de l'encoche : derrière les pages, elle ne déborde pas sur l'onglet voisin.
struct MacBackdrop: View {
    let isActive: Bool
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.macMetric) private var metric
    @Default(.moduleAccents) private var moduleAccents
    private let monitor = MacMonitor.shared

    var body: some View {
        GeometryReader { geo in
            MacCurve(
                samples: isPreview ? MacMonitor.example : monitor.samples, metric: metric, date: monitor.lastDate,
                interval: monitor.interval, isMoving: isActive && !isPreview
            )
            .frame(height: geo.size.height * 0.5)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// La courbe glisse en continu : la dernière mesure entre par la droite pendant que la suivante se prépare.
private struct MacCurve: View {
    let samples: [MacSample]
    let metric: MacMetric
    let date: Date
    let interval: TimeInterval
    let isMoving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tint = metric.tint
        // Le réseau n'a pas de maximum : la plus forte valeur visible, 1 Mo/s au moins.
        let peak = max(1_000_000, samples.map(\.received).max() ?? 0) * 1.1
        let levels = samples.map { min(1, max(0, metric.level($0, peak: peak))) }
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !isMoving || reduceMotion)) { timeline in
            Canvas { context, size in
                let elapsed = isMoving && !reduceMotion ? timeline.date.timeIntervalSince(date) / interval : 1
                let line = Self.path(levels, shift: min(max(elapsed, 0), 1), in: size)
                guard !line.isEmpty else { return }
                var area = line
                let bounds = line.boundingRect
                area.addLine(to: CGPoint(x: bounds.maxX, y: size.height))
                area.addLine(to: CGPoint(x: bounds.minX, y: size.height))
                area.closeSubpath()
                context.fill(
                    area, with: .linearGradient(
                        Gradient(colors: [tint.opacity(0.5), tint.opacity(0.06)]), startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)))
                // Pas encore mesuré : un trait pâle, jusqu'au bord.
                let start = line.boundingRect.minX
                if start > 0, let level = levels.first {
                    let y = size.height - 10 - CGFloat(level) * (size.height - 16)
                    context.stroke(
                        Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: start, y: y)) },
                        with: .color(tint.opacity(0.22)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }

    static func path(_ levels: [Double], shift: Double, in size: CGSize) -> Path {
        guard levels.count > 1 else { return Path() }
        let step = size.width / CGFloat(MacMonitor.length - 3)
        let points = levels.enumerated().map { index, level in
            CGPoint(
                x: size.width + step * (CGFloat(index - levels.count + 2) - shift),
                y: size.height - 10 - CGFloat(level) * (size.height - 16))
        }
        return Path { path in
            path.move(to: points[0])
            for (point, next) in zip(points.dropFirst(), points.dropFirst(2)) {
                path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
            }
            path.addLine(to: points[points.count - 1])
        }
    }
}

/// Encoche fermée : le processeur, et le réseau en face si les deux côtés sont pour le Mac.
struct MacSlot: View {
    let showsNetwork: Bool
    @State private var viewer = UUID().uuidString
    @Environment(\.isNotchPreview) private var isPreview
    private let monitor = MacMonitor.shared

    var body: some View {
        let sample = monitor.current ?? (isPreview ? MacMonitor.example.last : nil)
        HStack(spacing: 5) {
            Image(systemName: showsNetwork ? "arrow.down" : "cpu").font(.system(size: TextSize.caption, weight: .semibold))
                .foregroundStyle(showsNetwork ? MacMetric.network.tint : MacMetric.processor.tint)
            if let sample {
                let parts = MacFormat.parts(showsNetwork ? .network : .processor, sample)
                Text(verbatim: parts.number + " " + parts.unit).font(.system(size: TextSize.body, weight: .semibold).monospacedDigit()).fixedSize()
            }
        }
        .onAppear { if !isPreview { monitor.watch(viewer, every: 2) } }
        .onDisappear { monitor.leave(viewer) }
    }
}
