//
//  TimeTools.swift
//  MyNotch
//
//  Minuteur, chrono et Pomodoro. Tout se calcule depuis des dates : le temps reste juste
//  après une mise en veille ou un ralentissement du Mac.
//

import Defaults
import Foundation
import SwiftUI

struct Countdown: Equatable {
    static let maximum: TimeInterval = 86_340

    private(set) var total: TimeInterval
    private(set) var end: Date?
    private var paused: TimeInterval

    init(_ total: TimeInterval) {
        self.total = total
        paused = total
    }

    var isRunning: Bool { end != nil }

    func remaining(at now: Date) -> TimeInterval {
        max(0, end?.timeIntervalSince(now) ?? paused)
    }

    /// 1 au départ, 0 à la fin.
    func fraction(at now: Date) -> Double { total > 0 ? remaining(at: now) / total : 0 }

    func isOver(at now: Date) -> Bool { end.map { $0 <= now } ?? false }

    mutating func start(at now: Date) {
        if paused <= 0 { paused = total }
        end = now.addingTimeInterval(paused)
    }

    mutating func pause(at now: Date) {
        paused = remaining(at: now)
        end = nil
    }

    mutating func reset() { self = Countdown(total) }

    /// Ajoute ou retire du temps, sans descendre sous une minute.
    mutating func adjust(by seconds: TimeInterval, at now: Date) {
        let old = remaining(at: now)
        let new = min(max(old + seconds, 60), Self.maximum)
        guard new != old else { return }
        total = isRunning ? max(new, total + new - old) : new
        paused = new
        if isRunning { end = now.addingTimeInterval(new) }
    }
}

struct Stopwatch: Equatable {
    private var accumulated: TimeInterval = 0
    private(set) var startedAt: Date?
    private(set) var laps: [TimeInterval] = []

    var isRunning: Bool { startedAt != nil }
    var isZero: Bool { startedAt == nil && accumulated == 0 }

    func elapsed(at now: Date) -> TimeInterval {
        accumulated + (startedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    mutating func start(at now: Date) { startedAt = now }

    mutating func pause(at now: Date) {
        accumulated = elapsed(at: now)
        startedAt = nil
    }

    mutating func lap(at now: Date) { laps.append(elapsed(at: now)) }
}

struct Pomodoro: Equatable {
    enum Phase { case work, shortBreak, longBreak }

    struct Lengths: Equatable {
        var work: Int, shortBreak: Int, longBreak: Int

        static let classic = Lengths(work: 25, shortBreak: 5, longBreak: 15)
        static let long = Lengths(work: 50, shortBreak: 10, longBreak: 20)

        static var chosen: Lengths {
            Lengths(
                work: Defaults[.pomodoroWork], shortBreak: Defaults[.pomodoroBreak],
                longBreak: Defaults[.pomodoroLongBreak])
        }

        func seconds(_ phase: Phase) -> TimeInterval {
            switch phase {
            case .work: return TimeInterval(work * 60)
            case .shortBreak: return TimeInterval(shortBreak * 60)
            case .longBreak: return TimeInterval(longBreak * 60)
            }
        }
    }

    static let cycles = 4
    private(set) var phase = Phase.work
    /// 1 à 4 ; la longue pause suit le quatrième travail.
    private(set) var cycle = 1
    var countdown: Countdown
    private var previous: (phase: Phase, cycle: Int)?

    static func == (a: Self, b: Self) -> Bool {
        a.phase == b.phase && a.cycle == b.cycle && a.countdown == b.countdown
    }

    init(_ lengths: Lengths) { countdown = Countdown(lengths.seconds(.work)) }

    var isUntouched: Bool {
        phase == .work && cycle == 1 && !countdown.isRunning
            && countdown.remaining(at: .distantPast) == countdown.total
    }

    /// Phase suivante ; elle démarre seule si la précédente tournait.
    mutating func advance(_ lengths: Lengths, at now: Date) {
        let wasRunning = countdown.isRunning
        previous = (phase, cycle)
        switch phase {
        case .work: phase = cycle == Self.cycles ? .longBreak : .shortBreak
        case .shortBreak:
            phase = .work
            cycle += 1
        case .longBreak:
            phase = .work
            cycle = 1
        }
        countdown = Countdown(lengths.seconds(phase))
        if wasRunning { countdown.start(at: now) }
    }

    /// Revient à la phase précédente, pour cette durée.
    mutating func extend(by seconds: TimeInterval, at now: Date) {
        guard let previous else { return }
        (phase, cycle) = previous
        countdown = Countdown(seconds)
        countdown.start(at: now)
    }
}

// MARK: - Choix

enum TimeTool: String, CaseIterable, Identifiable, Defaults.Serializable {
    case timer, stopwatch, pomodoro

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .timer: return "Timer"
        case .stopwatch: return "Stopwatch"
        case .pomodoro: return "Pomodoro"
        }
    }

    var icon: String {
        switch self {
        case .timer: return "timer"
        case .stopwatch: return "stopwatch"
        case .pomodoro: return "brain.head.profile"
        }
    }
}

enum TimeTools: String, CaseIterable, Identifiable, Defaults.Serializable {
    case together, separate, withPomodoro

    var id: String { rawValue }

    var tools: [TimeTool] {
        switch self {
        case .together: return [.timer, .stopwatch]
        case .separate: return [.timer]
        case .withPomodoro: return [.timer, .stopwatch, .pomodoro]
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .together: return "Timer + stopwatch"
        case .separate: return "Separate tabs"
        case .withPomodoro: return "+ Pomodoro"
        }
    }
}

enum TimerSound: String, CaseIterable, Identifiable, Defaults.Serializable {
    case none, glass, hero, ping, submarine

    var id: String { rawValue }

    /// Noms des sons de macOS.
    var label: LocalizedStringKey {
        switch self {
        case .none: return "No sound"
        case .glass: return "Glass"
        case .hero: return "Hero"
        case .ping: return "Ping"
        case .submarine: return "Submarine"
        }
    }

    @MainActor
    func play() {
        guard self != .none else { return }
        NSSound(named: NSSound.Name(rawValue.capitalized))?.play()
    }
}

extension Defaults.Keys {
    static let showTimer = Key<Bool>("showTimer", default: true)
    static let showStopwatch = Key<Bool>("showStopwatch", default: true)
    static let timeTools = Key<TimeTools>("timeTools", default: .withPomodoro)
    static let currentTimeTool = Key<TimeTool>("currentTimeTool", default: .timer)
    static let timerPresets = Key<[Int]>("timerPresets", default: [5, 15, 25, 45])
    static let showTimerPresets = Key<Bool>("showTimerPresets", default: true)
    static let showTimerEnd = Key<Bool>("showTimerEnd", default: true)
    static let showLaps = Key<Bool>("showLaps", default: true)
    static let showHundredths = Key<Bool>("showHundredths", default: true)
    static let pomodoroWork = Key<Int>("pomodoroWork", default: Pomodoro.Lengths.classic.work)
    static let pomodoroBreak = Key<Int>("pomodoroBreak", default: Pomodoro.Lengths.classic.shortBreak)
    static let pomodoroLongBreak = Key<Int>("pomodoroLongBreak", default: Pomodoro.Lengths.classic.longBreak)
    static let timerSound = Key<TimerSound>("timerSound", default: .glass)
    static let showTimerNotice = Key<Bool>("showTimerNotice", default: true)
}

// MARK: - Horloge

/// L'état des trois outils et leur unique alarme.
@MainActor
@Observable
final class NotchClock {
    static let shared = NotchClock()

    private(set) var countdown = Countdown(25 * 60)
    private(set) var stopwatch = Stopwatch()
    private(set) var pomodoro = Pomodoro(.chosen)
    @ObservationIgnored private var alarm: Timer?
    @ObservationIgnored private var wakeObserver: Any?
    @ObservationIgnored private var lengthsTask: Task<Void, Never>?

    init() {
        // Une alarme prévue pendant la veille sonnerait en retard : on revérifie au réveil.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        lengthsTask = Task { [weak self] in
            for await _ in Defaults.updates([.pomodoroWork, .pomodoroBreak, .pomodoroLongBreak]) {
                guard let self, self.pomodoro.isUntouched else { continue }
                self.pomodoro = Pomodoro(.chosen)
            }
        }
    }

    /// L'outil qui tourne, montré dans l'encoche fermée.
    var runningTool: TimeTool? {
        if countdown.isRunning { return .timer }
        if pomodoro.countdown.isRunning { return .pomodoro }
        return stopwatch.isRunning ? .stopwatch : nil
    }

    var isTiming: Bool { runningTool != nil }

    // MARK: Minuteur

    func startTimer(minutes: Int) {
        countdown = Countdown(TimeInterval(minutes * 60))
        countdown.start(at: Date())
        schedule()
    }

    func toggleTimer() {
        if countdown.isRunning { countdown.pause(at: Date()) } else { countdown.start(at: Date()) }
        schedule()
    }

    func adjustTimer(minutes: Int) {
        countdown.adjust(by: TimeInterval(minutes * 60), at: Date())
        schedule()
    }

    func resetTimer() {
        countdown.reset()
        schedule()
    }

    // MARK: Chrono

    func toggleStopwatch() {
        if stopwatch.isRunning { stopwatch.pause(at: Date()) } else { stopwatch.start(at: Date()) }
    }

    func lap() { stopwatch.lap(at: Date()) }
    func resetStopwatch() { stopwatch = Stopwatch() }

    // MARK: Pomodoro

    func togglePomodoro() {
        if pomodoro.countdown.isRunning {
            pomodoro.countdown.pause(at: Date())
        } else {
            pomodoro.countdown.start(at: Date())
        }
        schedule()
    }

    func skipPhase() {
        pomodoro.advance(.chosen, at: Date())
        schedule()
    }

    /// Reprend la phase qui vient de finir pour quelques minutes de plus.
    func extendPomodoro(minutes: Int) {
        pomodoro.extend(by: TimeInterval(minutes * 60), at: Date())
        schedule()
    }

    func resetPomodoro() {
        pomodoro = Pomodoro(.chosen)
        schedule()
    }

    // MARK: Alarme

    private func schedule() {
        alarm?.invalidate()
        alarm = nil
        guard let next = [countdown.end, pomodoro.countdown.end].compactMap({ $0 }).min() else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        alarm = timer
    }

    func check(at now: Date = Date()) {
        if countdown.isOver(at: now) {
            let minutes = max(1, Int((countdown.total / 60).rounded()))
            countdown.reset()
            announce(.timer(minutes: minutes))
        }
        if pomodoro.countdown.isOver(at: now) {
            pomodoro.advance(.chosen, at: now)
            // L'annonce propose « Démarrer » ; sans elle, la phase suivante part seule.
            if Defaults[.showTimerNotice] { pomodoro.countdown.reset() }
            announce(
                .pomodoro(isBreak: pomodoro.phase != .work, minutes: Int(pomodoro.countdown.total / 60)))
        }
        schedule()
    }

    private func announce(_ end: NotchNotice.TimerEnd) {
        Defaults[.timerSound].play()
        guard Defaults[.showTimerNotice] else { return }
        NoticeCenter.shared.announce(
            NotchNotice(subject: "timer", content: .timerEnd(end), priority: .timer, duration: 20))
    }
}

// MARK: - Écriture

enum ClockText {
    /// 4:05, 25:00 ou 1:04:59.
    static func format(_ seconds: Int) -> String {
        let hours = seconds / 3600, minutes = seconds / 60 % 60, rest = seconds % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, rest)
            : String(format: "%02d:%02d", minutes, rest)
    }

    /// Un compte à rebours affiche la seconde entamée : 25:00 au départ, 00:00 à la fin.
    static func remaining(_ interval: TimeInterval) -> String { format(Int(interval.rounded(.up))) }
    static func elapsed(_ interval: TimeInterval) -> String { format(Int(interval)) }

    static func hundredths(_ interval: TimeInterval) -> String {
        String(format: "%02d", Int(interval * 100) % 100)
    }
}
