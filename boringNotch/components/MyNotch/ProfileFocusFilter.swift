//
//  ProfileFocusFilter.swift
//  MyNotch
//
//  Filtre de concentration : un mode de macOS active un profil, puis rend le précédent.
//

import AppIntents
import Defaults

struct ProfileEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "MyNotch profile"
    static let defaultQuery = ProfileQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ProfileQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ProfileEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [ProfileEntity] {
        Defaults[.notchProfiles].map { ProfileEntity(id: $0.id, name: $0.name) }
    }
}

struct ProfileFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "MyNotch profile"
    static let description: IntentDescription? = "Switches the notch to a profile while this Focus is on."

    /// Absent quand macOS signale la fin du mode.
    @Parameter(title: "Profile")
    var profile: ProfileEntity?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "MyNotch profile", subtitle: "\(profile?.name ?? "–")")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        NotchProfiles.focusChanged(to: profile?.id)
        return .result()
    }
}

extension Defaults.Keys {
    /// Le profil à rendre à la fin du mode de concentration ; vide hors concentration.
    static let profileBeforeFocus = Key<String>("profileBeforeFocus", default: "")
}

extension NotchProfiles {
    @MainActor
    static func focusChanged(to id: String?) {
        let previous = Defaults[.profileBeforeFocus]
        if let id {
            // D'un mode à l'autre, on garde le profil d'avant le premier.
            if previous.isEmpty { Defaults[.profileBeforeFocus] = Defaults[.activeProfileID] }
            activate(id)
        } else if !previous.isEmpty {
            Defaults[.profileBeforeFocus] = ""
            activate(previous)
        }
    }
}
