//
//  EventAnnouncer.swift
//  MyNotch
//
//  Prévient avant un rendez-vous et quand la pluie arrive.
//

import Defaults
import EventKit
import SwiftUI

extension Defaults.Keys {
    static let showEventNotice = Key<Bool>("showEventNotice", default: true)
    /// Minutes avant le rendez-vous.
    static let eventNoticeLead = Key<Int>("eventNoticeLead", default: 10)
    static let showRainNotice = Key<Bool>("showRainNotice", default: true)
    static let showLowBatteryNotice = Key<Bool>("showLowBatteryNotice", default: true)
}

@MainActor
final class EventAnnouncer {
    static let shared = EventAnnouncer()

    private static let snoozeDelay: TimeInterval = 5 * 60
    private var announced: [String: Date] = [:]
    private var snoozed: [String: Date] = [:]
    private var lastRain = Date.distantPast
    private var loop: Task<Void, Never>?

    func start() {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    func check(at now: Date = Date()) async {
        checkRain(at: now)
        guard Defaults[.showEventNotice], EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        let lead = TimeInterval(Defaults[.eventNoticeLead] * 60)
        let events = await CalendarManager.shared.events(from: now, to: now.addingTimeInterval(lead + 60))
        for event in events where isDue(event, lead: lead, at: now) { announce(event) }
        announced = announced.filter { $0.value > now.addingTimeInterval(-86_400) }
    }

    /// Une seule fois par rendez-vous, sauf « Plus tard ».
    func isDue(_ event: EventModel, lead: TimeInterval, at now: Date) -> Bool {
        guard !event.isAllDay, !event.type.isReminder, event.start > now,
            event.start.timeIntervalSince(now) <= lead
        else { return false }
        if let date = snoozed[event.occurrence] { return date <= now }
        return announced[event.occurrence] == nil
    }

    func announce(_ event: EventModel) {
        announced[event.occurrence] = event.start
        snoozed[event.occurrence] = nil
        NoticeCenter.shared.announce(
            NotchNotice(subject: "event-" + event.occurrence, content: .event(event), priority: .event, duration: 14))
    }

    /// Rappelle dans 5 minutes, ou une minute avant le début s'il est plus proche.
    func snooze(_ event: EventModel) {
        snoozed[event.occurrence] = min(
            Date().addingTimeInterval(Self.snoozeDelay), event.start.addingTimeInterval(-60))
        NoticeCenter.shared.remove("event-" + event.occurrence)
    }

    private func checkRain(at now: Date) {
        guard Defaults[.showRainNotice], now.timeIntervalSince(lastRain) > 3 * 3600,
            let minutes = WeatherManager.shared.rainMinutes
        else { return }
        lastRain = now
        NoticeCenter.shared.line(
            "rain", icon: "cloud.rain.fill", tint: Color(rgb: 0x7CC4FF), title: String(localized: "Rain"),
            detail: .text(String(localized: "In \(minutes) min")), priority: .rain, for: 5)
    }
}

// MARK: - Actions d'un rendez-vous

extension EventModel {
    struct Action: Equatable {
        let title: LocalizedStringKey
        let icon: String
        let url: URL
    }

    /// Un rendez-vous répété garde le même identifiant : la date le distingue.
    var occurrence: String { "\(id)-\(Int(start.timeIntervalSince1970))" }

    private static let meetingHosts = [
        "zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "whereby.com",
        "facetime.apple.com", "meet.jit.si",
    ]

    /// Lien d'une visio connue, cherché dans l'adresse web, le lieu puis les notes.
    var meetingURL: URL? {
        let texts = [url?.absoluteString, location, notes].compactMap { $0 }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for text in texts {
            let range = NSRange(text.startIndex..., in: text)
            let match = detector.matches(in: text, range: range).lazy.compactMap(\.url).first { url in
                guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
                return Self.meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
            }
            if let match { return match }
        }
        return nil
    }

    /// Le lieu, sauf si c'est un lien.
    var placeName: String? {
        guard let first = location?.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespaces),
            !first.isEmpty, !first.contains("://")
        else { return nil }
        return first
    }

    var directionsURL: URL? {
        guard placeName != nil, let location else { return nil }
        var components = URLComponents(string: "maps://")
        components?.queryItems = [
            URLQueryItem(name: "daddr", value: location.replacingOccurrences(of: "\n", with: ", "))
        ]
        return components?.url
    }

    /// Rejoindre la visio, sinon l'itinéraire vers le lieu.
    var action: Action? {
        if let meetingURL { return Action(title: "Join", icon: "video.fill", url: meetingURL) }
        return directionsURL.map { Action(title: "Directions", icon: "mappin.and.ellipse", url: $0) }
    }

    func startsIn(from now: Date = Date()) -> String {
        let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
        return minutes > 0 ? String(localized: "In \(minutes) min") : String(localized: "Now")
    }
}
