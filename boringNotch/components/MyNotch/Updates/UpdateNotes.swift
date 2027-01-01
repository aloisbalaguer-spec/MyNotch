//
//  UpdateNotes.swift
//  MyNotch
//
//  Ce qui change dans cette version, rangé dans l'app par publication/preparer-version.sh.
//

import Foundation

struct UpdateNote: Equatable, Identifiable {
    let title: String
    let text: String
    var id: String { title + text }

    /// Vide dans une version de travail.
    @MainActor static let current: [UpdateNote] = {
        #if DEBUG
        if NotchSelfCheck.isRequested {
            return parse("- Annonces : elles naissent de l'encoche en goutte d'eau.\n- Luminosité : la barre est blanche.")
        }
        #endif
        return bundled
    }()

    private static let bundled: [UpdateNote] = Bundle.main.url(forResource: "Nouveautes", withExtension: "md")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(parse) ?? []

    /// Une nouveauté par ligne : « - Titre : phrase. »
    static func parse(_ markdown: String) -> [UpdateNote] {
        markdown.components(separatedBy: .newlines).compactMap { line in
            let line = line.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("- ") else { return nil }
            let note = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
            guard let colon = note.range(of: ":") else { return UpdateNote(title: note, text: "") }
            let text = note[colon.upperBound...].trimmingCharacters(in: .whitespaces)
            return UpdateNote(
                title: note[..<colon.lowerBound].trimmingCharacters(in: .whitespaces),
                text: text.prefix(1).uppercased() + text.dropFirst())
        }
    }
}
