//
//  TimePanes.swift
//  MyNotch
//
//  L'onglet Temps, l'onglet Chrono séparé et le temps dans l'encoche fermée.
//

import Defaults
import SwiftUI

struct TimersPane: View {
    @Default(.timeTools) private var timeTools
    @Default(.currentTimeTool) private var chosen

    private var tool: TimeTool { timeTools.tools.contains(chosen) ? chosen : .timer }

    var body: some View {
        TimePaneLayout {
            switch tool {
            case .timer: TimerFace()
            case .stopwatch: StopwatchFace()
            case .pomodoro: PomodoroFace()
            }
        } controls: {
            if timeTools.tools.count > 1 {
                SlidingSegment(
                    items: timeTools.tools.map { SegmentOption($0, $0.label) }, selection: tool
                ) { chosen = $0 }
            }
            switch tool {
            case .timer: TimerControls()
            case .stopwatch: StopwatchControls()
            case .pomodoro: PomodoroControls()
            }
        }
    }
}

struct StopwatchPane: View {
    var body: some View { TimePaneLayout { StopwatchFace() } controls: { StopwatchControls() } }
}

private struct TimePaneLayout<Face: View, Controls: View>: View {
    @ViewBuilder let face: () -> Face
    @ViewBuilder let controls: () -> Controls
    @Environment(\.notchScale) private var scale

    var body: some View {
        HStack {
            face()
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 11 * scale) { controls() }
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Cadrans

private struct ClockFace: View {
    let layout: TimerLayout
    let fraction: Double
    let text: String
    var small: String?
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    var body: some View {
        switch layout {
        case .digits:
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                digits(54)
                if let small {
                    Text(verbatim: "," + small)
                        .font(.system(size: 27 * scale, weight: .bold).monospacedDigit())
                        .foregroundStyle(NotchTheme.secondary)
                }
            }
        case .ring:
            ZStack {
                NotchRing(fraction: fraction, color: accent, lineWidth: 9 * scale)
                digits(text.count > 5 ? 20 : 27)
            }
            .frame(width: 124 * scale, height: 124 * scale)
        }
    }

    private func digits(_ size: CGFloat) -> some View {
        Text(verbatim: text).font(.system(size: size * scale, weight: .bold).monospacedDigit()).fixedSize()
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

private struct TimerFace: View {
    private let clock = NotchClock.shared
    @Default(.timerLayout) private var layout

    var body: some View {
        CountdownTimeline(countdown: clock.countdown) { now in
            ClockFace(
                layout: layout, fraction: clock.countdown.fraction(at: now),
                text: ClockText.remaining(clock.countdown.remaining(at: now)))
        }
    }
}

private struct PomodoroFace: View {
    private let clock = NotchClock.shared
    @Default(.timerLayout) private var layout

    var body: some View {
        let countdown = clock.pomodoro.countdown
        CountdownTimeline(countdown: countdown) { now in
            ClockFace(
                layout: layout, fraction: countdown.fraction(at: now),
                text: ClockText.remaining(countdown.remaining(at: now)))
        }
    }
}

private struct StopwatchFace: View {
    private let clock = NotchClock.shared
    @Default(.stopwatchLayout) private var layout
    @Default(.showHundredths) private var showHundredths

    var body: some View {
        let isPrecise = showHundredths && layout == .digits
        TimelineView(
            .animation(minimumInterval: isPrecise ? 1.0 / 30 : 0.2, paused: !clock.stopwatch.isRunning)
        ) { _ in
            let elapsed = clock.stopwatch.elapsed(at: Date())
            ClockFace(
                layout: layout, fraction: elapsed.truncatingRemainder(dividingBy: 60) / 60,
                text: ClockText.elapsed(elapsed), small: isPrecise ? ClockText.hundredths(elapsed) : nil)
        }
    }
}

// MARK: - Commandes

private struct TimerControls: View {
    private let clock = NotchClock.shared
    @Default(.timerPresets) private var presets
    @Default(.showTimerPresets) private var showPresets
    @Default(.showTimerEnd) private var showEnd
    @Environment(\.notchScale) private var scale

    var body: some View {
        if showPresets {
            HStack(spacing: 6) {
                ForEach(presets, id: \.self) { minutes in
                    NotchCapsuleButton(title: "\(minutes) min") { clock.startTimer(minutes: minutes) }
                }
            }
        }
        HStack(spacing: 8) {
            if showEnd {
                TimelineView(.everyMinute) { _ in
                    let end = Date().addingTimeInterval(clock.countdown.remaining(at: Date()))
                    Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 12.5 * scale).monospacedDigit())
                        .foregroundStyle(NotchTheme.secondary)
                }
            }
            NotchIconButton(icon: "minus", label: "Remove a minute", diameter: 28, iconSize: 12) {
                clock.adjustTimer(minutes: -1)
            }
            NotchIconButton(icon: "plus", label: "Add a minute", diameter: 28, iconSize: 12) {
                clock.adjustTimer(minutes: 1)
            }
            if !clock.countdown.isRunning,
                clock.countdown.remaining(at: Date()) < clock.countdown.total
            {
                NotchCapsuleButton(title: "Reset") { clock.resetTimer() }
            }
            NotchCapsuleButton(title: clock.countdown.isRunning ? "Pause" : "Start", isProminent: true) {
                clock.toggleTimer()
            }
        }
    }
}

private struct StopwatchControls: View {
    private let clock = NotchClock.shared
    @Default(.showLaps) private var showLaps
    @Environment(\.notchScale) private var scale

    var body: some View {
        if showLaps {
            VStack(alignment: .trailing, spacing: 1) {
                let laps = Array(clock.stopwatch.laps.enumerated()).suffix(2)
                if laps.isEmpty { Text("No laps") }
                ForEach(laps, id: \.offset) { index, time in
                    Text("Lap \(index + 1) · \(ClockText.elapsed(time)),\(ClockText.hundredths(time))")
                }
            }
            .font(.system(size: 12.5 * scale).monospacedDigit())
            .foregroundStyle(NotchTheme.secondary)
            .frame(height: 34 * scale)
        }
        HStack(spacing: 8) {
            if clock.stopwatch.isRunning {
                if showLaps { NotchCapsuleButton(title: "Lap") { clock.lap() } }
            } else if !clock.stopwatch.isZero {
                NotchCapsuleButton(title: "Reset") { clock.resetStopwatch() }
            }
            NotchCapsuleButton(title: clock.stopwatch.isRunning ? "Pause" : "Start", isProminent: true) {
                clock.toggleStopwatch()
            }
        }
    }
}

private struct PomodoroControls: View {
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
        HStack(spacing: 8) {
            Text(phase).fontWeight(.semibold)
            Text("cycle \(cycle) of \(Pomodoro.cycles)").foregroundStyle(NotchTheme.secondary)
            HStack(spacing: 4) {
                ForEach(1...Pomodoro.cycles, id: \.self) { index in
                    Capsule().fill(index <= cycle ? accent : NotchTheme.track).frame(width: 18, height: 5)
                }
            }
            .accessibilityHidden(true)
        }
        .font(.system(size: 13 * scale))
        HStack(spacing: 8) {
            if !clock.pomodoro.isUntouched && !clock.pomodoro.countdown.isRunning {
                NotchCapsuleButton(title: "Reset") { clock.resetPomodoro() }
            }
            NotchCapsuleButton(title: "Skip") { clock.skipPhase() }
            NotchCapsuleButton(
                title: clock.pomodoro.countdown.isRunning ? "Pause" : "Start", isProminent: true
            ) { clock.togglePomodoro() }
        }
    }
}

// MARK: - Encoche fermée

struct TimerSlot: View {
    private let clock = NotchClock.shared
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: (clock.runningTool ?? .timer).icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(NotchViews.timer.accent)
            switch clock.runningTool {
            case .stopwatch:
                TimelineView(.periodic(from: clock.stopwatch.startedAt ?? .now, by: 1)) { _ in
                    text(ClockText.elapsed(clock.stopwatch.elapsed(at: Date())))
                }
            case .pomodoro: countdown(clock.pomodoro.countdown)
            case .timer, nil: countdown(clock.countdown)
            }
        }
    }

    private func countdown(_ countdown: Countdown) -> some View {
        CountdownTimeline(countdown: countdown) { text(ClockText.remaining(countdown.remaining(at: $0))) }
    }

    private func text(_ value: String) -> some View {
        Text(verbatim: value).font(.system(size: 12, weight: .semibold).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// Annonce de part et d'autre de l'encoche.
struct NotchNoticeView: View {
    static let sideWidth: CGFloat = 150

    let notice: NotchNotice
    let notchWidth: CGFloat
    let height: CGFloat
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: notice.icon).foregroundStyle(notchAccent.color)
                Text(verbatim: notice.title).lineLimit(1)
            }
            .padding(.leading, 6)
            .frame(width: Self.sideWidth, alignment: .leading)
            Color.clear.frame(width: notchWidth)
            Text(verbatim: notice.detail)
                .monospacedDigit()
                .foregroundStyle(NotchTheme.positive)
                .lineLimit(1)
                .padding(.trailing, 6)
                .frame(width: Self.sideWidth, alignment: .trailing)
        }
        .font(.system(size: 12.5, weight: .semibold))
        .frame(height: height)
        .accessibilityElement(children: .combine)
    }
}
