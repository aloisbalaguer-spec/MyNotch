//
//  NoticeCenter.swift
//  MyNotch
//
//  Les annonces : l'une après l'autre, la plus urgente d'abord.
//

import Defaults
import SwiftUI

struct NotchNotice: Equatable {
    /// Ce qui suit le titre d'une annonce sur la ligne.
    enum Detail: Equatable {
        case text(String)
        case battery(Int, isCharging: Bool)
    }

    enum Content: Equatable {
        case line(icon: String, tint: Color?, title: String, detail: Detail)
        /// Le morceau en cours, lu dans le lecteur.
        case track
        case event(EventModel)
        case timerEnd(TimerEnd)
        case update(Update)
    }

    enum Update: Equatable { case ready, installed }

    enum TimerEnd: Equatable {
        case timer(minutes: Int)
        case pomodoro(isBreak: Bool, minutes: Int)
    }

    enum Priority: Int, Comparable {
        case track, device, update, rain, event, lowBattery, timer
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// Deux annonces de même sujet se remplacent.
    let subject: String
    let content: Content
    let priority: Priority
    let duration: TimeInterval

    /// Une carte à boutons : la souris doit pouvoir y aller sans ouvrir l'encoche.
    var hasButtons: Bool {
        switch content {
        case .event, .timerEnd, .update: return true
        case .line, .track: return false
        }
    }
}

/// L'ordre de passage, sans minuterie : facile à vérifier.
struct NoticeQueue {
    private(set) var current: NotchNotice?
    private(set) var waiting: [NotchNotice] = []

    /// Vrai si l'annonce affichée a changé.
    mutating func add(_ notice: NotchNotice) -> Bool {
        waiting.removeAll { $0.subject == notice.subject }
        guard let shown = current, shown.subject != notice.subject else {
            current = notice
            return true
        }
        if notice.priority > shown.priority {
            insert(shown)
            current = notice
            return true
        }
        insert(notice)
        return false
    }

    mutating func next() { current = waiting.isEmpty ? nil : waiting.removeFirst() }

    mutating func remove(_ subject: String) -> Bool {
        waiting.removeAll { $0.subject == subject }
        guard current?.subject == subject else { return false }
        next()
        return true
    }

    private mutating func insert(_ notice: NotchNotice) {
        let place = waiting.firstIndex { $0.priority < notice.priority } ?? waiting.count
        waiting.insert(notice, at: place)
    }
}

@MainActor
@Observable
final class NoticeCenter {
    static let shared = NoticeCenter()

    private var queue = NoticeQueue()
    var current: NotchNotice? { queue.current }

    /// La souris est sur l'annonce : elle reste.
    var isHeld = false {
        didSet { if isHeld != oldValue { isHeld ? timer?.cancel() : schedule() } }
    }

    @ObservationIgnored private var timer: Task<Void, Never>?

    func announce(_ notice: NotchNotice) {
        var updated = queue
        let changed = updated.add(notice)
        withAnimation(NotchTheme.openAnimation) { queue = updated }
        if changed { schedule() }
    }

    func line(
        _ subject: String, icon: String, tint: Color? = nil, title: String, detail: NotchNotice.Detail,
        priority: NotchNotice.Priority = .device, for duration: TimeInterval = 3
    ) {
        announce(
            NotchNotice(
                subject: subject, content: .line(icon: icon, tint: tint, title: title, detail: detail),
                priority: priority, duration: duration))
    }

    func dismiss() {
        var updated = queue
        updated.next()
        withAnimation(NotchTheme.openAnimation) { queue = updated }
        isHeld = false
        schedule()
    }

    func remove(_ subject: String) {
        var updated = queue
        guard updated.remove(subject) else { return queue = updated }
        withAnimation(NotchTheme.openAnimation) { queue = updated }
        schedule()
    }

    private func schedule() {
        timer?.cancel()
        guard let current, !isHeld else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(current.duration))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}
