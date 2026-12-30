//
//  TimePanes.swift
//  MyNotch
//
//  L'onglet Temps en très grands chiffres, le chrono séparé et le temps dans l'encoche fermée.
//

import Defaults
import SwiftUI

struct TimersPane: View {
    @Default(.timeTools) private var timeTools
    @Default(.currentTimeTool) private var chosen

    private var tool: TimeTool { timeTools.tools.contains(chosen) ? chosen : .timer }

    var body: some View {
        TimePaneLayout(tool: tool) {
            if timeTools.tools.count > 1 {
                SlidingSegment(
                    items: timeTools.tools.map { SegmentOption($0, $0.label) }, selection: tool
                ) { chosen = $0 }
            } else {
                Text(tool.label).font(.system(size: TextSize.title, weight: .semibold))
            }
        }
    }
}

struct StopwatchPane: View {
    var body: some View {
        TimePaneLayout(tool: .stopwatch) {
            Text(TimeTool.stopwatch.label).font(.system(size: TextSize.title, weight: .semibold))
        }
    }
}

/// En haut le choix et les détails, au milieu le temps et les commandes, en bas l'avancement.
private struct TimePaneLayout<Leading: View>: View {
    let tool: TimeTool
    @ViewBuilder let leading: () -> Leading
    private let clock = NotchClock.shared
    @Environment(\.notchScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                leading()
                Spacer(minLength: 8)
                details
            }
            .frame(height: 33 * scale)
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 14) {
                face
                Spacer(minLength: 8)
                controls
            }
            Spacer(minLength: 0)
            progress
        }
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private var details: some View {
        switch tool {
        case .timer: TimerPresets()
        case .stopwatch: LapsLine()
        case .pomodoro: PomodoroCycle()
        }
    }

    @ViewBuilder
    private var face: some View {
        switch tool {
        case .timer:
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                CountdownDigits(countdown: clock.countdown)
                TimerEndLabel()
            }
        case .stopwatch: StopwatchDigits()
        case .pomodoro: CountdownDigits(countdown: clock.pomodoro.countdown)
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch tool {
        case .timer: TimerControls()
        case .stopwatch: StopwatchControls()
        case .pomodoro: PomodoroControls()
        }
    }

    @ViewBuilder
    private var progress: some View {
        switch tool {
        case .timer: CountdownBar(countdown: clock.countdown)
        case .pomodoro: CountdownBar(countdown: clock.pomodoro.countdown)
        case .stopwatch:
            TimelineView(.animation(minimumInterval: 0.1, paused: !clock.stopwatch.isRunning)) { _ in
                let elapsed = clock.stopwatch.elapsed(at: Date())
                TimeBar(fraction: elapsed.truncatingRemainder(dividingBy: 60) / 60)
            }
        }
    }
}

// MARK: - Chiffres et avancement

private struct BigDigits: View {
    let text: String
    var small: String?
    @Environment(\.notchScale) private var scale

    var body: some View {
        // Au-delà d'une heure, le temps est plus long : il se resserre sans pousser les commandes.
        let size: CGFloat = text.count > 5 ? 62 : 82
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: text).font(.system(size: size * scale, weight: .bold).monospacedDigit())
                .tracking(-0.045 * size * scale)
            if let small {
                Text(verbatim: "," + small)
                    .font(.system(size: size * 0.44 * scale, weight: .bold).monospacedDigit())
                    .foregroundStyle(NotchTheme.secondary)
                    .padding(.leading, 4 * scale)
            }
        }
        .fixedSize()
        .frame(height: 78 * scale)
        .accessibilityElement(children: .combine)
    }
}

/// Se redessine à chaque seconde du compte à rebours, et pas du tout à l'arrêt.
private struct CountdownTimeline<Content: View>: View {
    let countdown: Countdown
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        if let end = countdown.end {
            // Une origine passée, calée sur la fin : l'affichage change à la seconde exacte.
            TimelineView(.periodic(from: end.addingTimeInterval(-2 * Countdown.maximum), by: 1)) {
                content(max($0.date, Date()))
            }
        } else {
            content(Date())
        }
    }
}

private struct CountdownDigits: View {
    let countdown: Countdown

    var body: some View {
        CountdownTimeline(countdown: countdown) { now in
            let remaining = countdown.remaining(at: now)
            BigDigits(text: ClockText.remaining(remaining))
                .modifier(LastSeconds(isOn: countdown.isRunning && remaining <= LastSeconds.count))
        }
    }
}

/// Dernières secondes : couleur d'accent et battement doux.
private struct LastSeconds: ViewModifier {
    static let count: TimeInterval = 10
    let isOn: Bool
    @Environment(\.notchAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isOn ? accent : NotchTheme.text)
            .phaseAnimator([1, isOn && !reduceMotion ? 0.45 : 1]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.5) }
            .id(isOn)
    }
}

private struct StopwatchDigits: View {
    private let clock = NotchClock.shared
    @Default(.showHundredths) private var showHundredths

    var body: some View {
        TimelineView(
            .animation(minimumInterval: showHundredths ? 1.0 / 30 : 0.2, paused: !clock.stopwatch.isRunning)
        ) { _ in
            let elapsed = clock.stopwatch.elapsed(at: Date())
            BigDigits(
                text: ClockText.elapsed(elapsed), small: showHundredths ? ClockText.hundredths(elapsed) : nil)
        }
    }
}

private struct TimeBar: View {
    let fraction: Double
    @Environment(\.notchAccent) private var accent

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(NotchTheme.track)
                .overlay(alignment: .leading) {
                    Capsule().fill(accent).frame(width: geo.size.width * min(max(fraction, 0), 1))
                }
                .clipShape(Capsule())
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }
}

private struct CountdownBar: View {
    let countdown: Countdown

    var body: some View {
        CountdownTimeline(countdown: countdown) { now in
            TimeBar(fraction: countdown.fraction(at: now))
                .animation(countdown.isRunning ? .linear(duration: 1) : .smooth, value: countdown.fraction(at: now))
        }
    }
}

struct NotchRing: View {
    let fraction: Double
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(NotchTheme.track, lineWidth: lineWidth)
            Circle().trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

// MARK: - Détails et commandes

private struct TimerPresets: View {
    private let clock = NotchClock.shared
    @Default(.timerPresets) private var presets
    @Default(.showTimerPresets) private var showPresets

    var body: some View {
        if showPresets {
            HStack(spacing: 6) {
                ForEach(presets, id: \.self) { minutes in
                    NotchCapsuleButton(title: "\(minutes) min") { clock.startTimer(minutes: minutes) }
                }
            }
        }
    }
}

private struct TimerEndLabel: View {
    private let clock = NotchClock.shared
    @Default(.showTimerEnd) private var showEnd
    @Environment(\.notchScale) private var scale

    var body: some View {
        if showEnd {
            TimelineView(.everyMinute) { _ in
                let end = Date().addingTimeInterval(clock.countdown.remaining(at: Date()))
                Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: TextSize.body * scale).monospacedDigit())
                    .foregroundStyle(NotchTheme.secondary)
                    .lineLimit(1)
            }
        }
    }
}

private struct LapsLine: View {
    private let clock = NotchClock.shared
    @Default(.showLaps) private var showLaps
    @Environment(\.notchScale) private var scale

    var body: some View {
        if showLaps, let last = clock.stopwatch.laps.last {
            Text("Lap \(clock.stopwatch.laps.count) · \(ClockText.elapsed(last)),\(ClockText.hundredths(last))")
                .font(.system(size: TextSize.body * scale).monospacedDigit())
                .foregroundStyle(NotchTheme.secondary)
        }
    }
}

private struct PomodoroCycle: View {
    private let clock = NotchClock.shared
    @Environment(\.notchAccent) private var accent
    @Environment(\.notchScale) private var scale

    private var phase: LocalizedStringKey {
        switch clock.pomodoro.phase {
        case .work: return "Work"
        case .shortBreak: return "Break"
        case .longBreak: return "Long break"
        }
    }

    var body: some View {
        let cycle = clock.pomodoro.cycle
        HStack(spacing: 9) {
            Text(phase).fontWeight(.semibold)
            Text("cycle \(cycle) of \(Pomodoro.cycles)").foregroundStyle(NotchTheme.secondary)
            HStack(spacing: 4) {
                ForEach(1...Pomodoro.cycles, id: \.self) { index in
                    Capsule().fill(index <= cycle ? accent : NotchTheme.track).frame(width: 18, height: 5)
                }
            }
            .accessibilityHidden(true)
        }
        .font(.system(size: TextSize.body * scale))
    }
}

/// Grand bouton rond : lecture ou pause.
private struct PlayButton: View {
    let isRunning: Bool
    let action: () -> Void
    @Environment(\.notchScale) private var scale

    var body: some View {
        Button(action: action) {
            Image(systemName: isRunning ? "pause.fill" : "play.fill")
                .font(.system(size: TextSize.large * scale, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(NotchTheme.onAccent)
                .frame(width: 54 * scale, height: 54 * scale)
                .background(Circle().fill(.white))
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityLabel(Text(isRunning ? "Pause" : "Start"))
    }
}

private struct RoundButton<Label: View>: View {
    let name: LocalizedStringKey
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var isHovering = false
    @Environment(\.notchScale) private var scale

    var body: some View {
        Button(action: action) {
            label()
                .font(.system(size: TextSize.body * scale, weight: .semibold))
                .frame(width: 40 * scale, height: 40 * scale)
                .background(Circle().fill(.white.opacity(isHovering ? 0.2 : 0.12)))
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle())
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(name))
        .help(Text(name))
    }
}

private struct ResetButton: View {
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        RoundButton(name: "Reset", action: action) { Image(systemName: "arrow.counterclockwise") }
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.4)
    }
}

private struct TimerControls: View {
    private let clock = NotchClock.shared

    var body: some View {
        let countdown = clock.countdown
        HStack(spacing: 9) {
            if !countdown.isRunning, countdown.remaining(at: .distantPast) < countdown.total {
                ResetButton(isEnabled: true) { clock.resetTimer() }
            }
            RoundButton(name: "Remove a minute") { clock.adjustTimer(minutes: -1) } label: { Text(verbatim: "−1") }
            PlayButton(isRunning: countdown.isRunning) { clock.toggleTimer() }
            RoundButton(name: "Add a minute") { clock.adjustTimer(minutes: 1) } label: { Text(verbatim: "+1") }
        }
    }
}

private struct StopwatchControls: View {
    private let clock = NotchClock.shared
    @Default(.showLaps) private var showLaps

    var body: some View {
        HStack(spacing: 9) {
            ResetButton(isEnabled: !clock.stopwatch.isZero && !clock.stopwatch.isRunning) { clock.resetStopwatch() }
            PlayButton(isRunning: clock.stopwatch.isRunning) { clock.toggleStopwatch() }
            if showLaps {
                RoundButton(name: "Lap") { clock.lap() } label: { Image(systemName: "flag.fill") }
                    .disabled(!clock.stopwatch.isRunning)
                    .opacity(clock.stopwatch.isRunning ? 1 : 0.4)
            }
        }
    }
}

private struct PomodoroControls: View {
    private let clock = NotchClock.shared

    var body: some View {
        HStack(spacing: 9) {
            ResetButton(isEnabled: !clock.pomodoro.isUntouched) { clock.resetPomodoro() }
            PlayButton(isRunning: clock.pomodoro.countdown.isRunning) { clock.togglePomodoro() }
            RoundButton(name: "Skip") { clock.skipPhase() } label: { Image(systemName: "forward.end.fill") }
        }
    }
}

// MARK: - Encoche fermée

/// Un petit anneau qui se vide, et le temps.
struct TimerSlot: View {
    enum Part { case ring, time, both }

    static let width: CGFloat = 78
    let part: Part
    private let clock = NotchClock.shared
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        Group {
            switch clock.runningTool {
            case .stopwatch:
                TimelineView(.periodic(from: clock.stopwatch.startedAt ?? .now, by: 1)) { _ in
                    let elapsed = clock.stopwatch.elapsed(at: Date())
                    content(
                        fraction: elapsed.truncatingRemainder(dividingBy: 60) / 60, text: ClockText.elapsed(elapsed))
                }
            case .pomodoro: countdown(clock.pomodoro.countdown)
            case .timer, nil: countdown(clock.countdown)
            }
        }
        .environment(\.notchAccent, NotchViews.timer.accent)
    }

    private func countdown(_ countdown: Countdown) -> some View {
        CountdownTimeline(countdown: countdown) { now in
            let remaining = countdown.remaining(at: now)
            content(fraction: countdown.fraction(at: now), text: ClockText.remaining(remaining))
                .modifier(LastSeconds(isOn: countdown.isRunning && remaining <= LastSeconds.count))
        }
    }

    private func content(fraction: Double, text: String) -> some View {
        HStack(spacing: 7) {
            if part != .time {
                NotchRing(fraction: fraction, color: NotchViews.timer.accent, lineWidth: 2.8)
                    .frame(width: 19, height: 19)
                    .animation(.linear(duration: 1), value: fraction)
            }
            if part != .ring {
                Text(verbatim: text).font(.system(size: TextSize.body, weight: .semibold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}
