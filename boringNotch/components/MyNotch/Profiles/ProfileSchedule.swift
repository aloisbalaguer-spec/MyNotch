//
//  ProfileSchedule.swift
//  MyNotch
//
//  Un profil selon l'heure. Agit en arrière-plan, seulement au passage d'une heure choisie :
//  un profil changé à la main tient donc jusqu'à la suivante.
//

import Defaults
import Foundation

struct ProfileHour: Codable, Identifiable, Equatable, Defaults.Serializable {
    let id: UUID
    let profileID: String
    /// Minutes depuis minuit.
    let minute: Int

    init(id: UUID = UUID(), profileID: String, minute: Int) {
        self.id = id
        self.profileID = profileID
        self.minute = minute
    }
}

// Hors des réglages de chaque profil : l'horaire est commun à tous.
extension Defaults.Keys {
    static let profileScheduleOn = Key<Bool>("profileScheduleOn", default: false)
    static let profileHours = Key<[ProfileHour]>("profileHours", default: [])
    /// La dernière plage appliquée, pour ne pas la réappliquer après un choix à la main.
    static let lastProfileHour = Key<String>("lastProfileHour", default: "")
}

@MainActor
final class ProfileSchedule {
    static let shared = ProfileSchedule()
    static let day = 24 * 60
    static let step = 15

    private var loop: Task<Void, Never>?

    func start() {
        loop = Task { [weak self] in
            while !Task.isCancelled {
                self?.check()
                try? await Task.sleep(for: .seconds(15), tolerance: .seconds(3))
            }
        }
    }

    func check(at now: Date = Date(), calendar: Calendar = .current) {
        guard Defaults[.profileScheduleOn],
            let (hour, key) = Self.current(Self.valid(Defaults[.profileHours]), at: now, calendar: calendar),
            key != Defaults[.lastProfileHour]
        else { return }
        Defaults[.lastProfileHour] = key
        if Defaults[.profileBeforeFocus].isEmpty {
            NotchProfiles.activate(hour.profileID)
        } else {
            // Un mode de concentration passe avant : le profil de l'heure viendra à sa fin.
            Defaults[.profileBeforeFocus] = hour.profileID
        }
    }

    // MARK: Règles

    /// Triées, sans les profils supprimés.
    static func valid(_ hours: [ProfileHour]) -> [ProfileHour] {
        let known = Set(Defaults[.notchProfiles].map(\.id))
        return hours.filter { known.contains($0.profileID) }.sorted { $0.minute < $1.minute }
    }

    /// La plage en cours et une clé propre à ce jour. Avant la première heure, celle de la veille continue.
    static func current(_ hours: [ProfileHour], at now: Date, calendar: Calendar) -> (ProfileHour, String)? {
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let today = calendar.startOfDay(for: now)
        let started = hours.last { $0.minute <= minute }
        guard let hour = started ?? hours.last,
            let date = started != nil ? today : calendar.date(byAdding: .day, value: -1, to: today)
        else { return nil }
        return (hour, "\(Int(date.timeIntervalSince1970))-\(hour.minute)-\(hour.profileID)")
    }

    // MARK: Modifications

    /// Un horaire de départ, à partir des profils existants.
    static func proposal(_ profiles: [NotchProfile]) -> [ProfileHour] {
        let known = Set(profiles.map(\.id))
        let usual = [("everyday", 8 * 60), ("evening", 19 * 60)].filter { known.contains($0.0) }
        let chosen = usual.count == 2 ? usual : zip(profiles.map(\.id), [8 * 60, 19 * 60]).map { ($0, $1) }
        return chosen.map { ProfileHour(profileID: $0.0, minute: $0.1) }
    }

    func setOn(_ isOn: Bool) {
        if isOn, Self.valid(Defaults[.profileHours]).isEmpty { Defaults[.profileHours] = Self.proposal(Defaults[.notchProfiles]) }
        Defaults[.lastProfileHour] = ""
        Defaults[.profileScheduleOn] = isOn
        check()
    }

    /// Refuse une heure déjà prise : deux profils ne peuvent pas commencer ensemble.
    func update(_ hour: ProfileHour, minute: Int? = nil, profileID: String? = nil) {
        let changed = ProfileHour(id: hour.id, profileID: profileID ?? hour.profileID, minute: minute ?? hour.minute)
        let others = Self.valid(Defaults[.profileHours]).filter { $0.id != hour.id }
        guard (0..<Self.day).contains(changed.minute), !others.contains(where: { $0.minute == changed.minute }) else { return }
        save(others + [changed])
    }

    /// Au milieu de la plus longue plage, avec un profil encore absent si possible.
    func add() {
        let hours = Self.valid(Defaults[.profileHours])
        guard let minute = Self.freeMinute(hours) else { return }
        let ids = Defaults[.notchProfiles].map(\.id)
        guard let id = ids.first(where: { id in !hours.contains { $0.profileID == id } }) ?? ids.first else { return }
        save(hours + [ProfileHour(profileID: id, minute: minute)])
    }

    static func freeMinute(_ hours: [ProfileHour]) -> Int? {
        guard let first = hours.first else { return 8 * 60 }
        let ends = hours.dropFirst().map(\.minute) + [first.minute + day]
        guard let longest = zip(hours.map(\.minute), ends).max(by: { $0.1 - $0.0 < $1.1 - $1.0 }),
            longest.1 - longest.0 >= 2 * step
        else { return nil }
        return ((longest.0 + longest.1) / 2 / step * step) % day
    }

    func remove(_ hour: ProfileHour) { save(Self.valid(Defaults[.profileHours]).filter { $0.id != hour.id }) }

    private func save(_ hours: [ProfileHour]) {
        Defaults[.profileHours] = hours.sorted { $0.minute < $1.minute }
        check()
    }
}
