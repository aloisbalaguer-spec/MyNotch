//
//  NotesStore.swift
//  MyNotch
//
//  La note et les tâches, gardées sur ce Mac.
//

import Defaults
import Foundation

struct NoteTask: Codable, Identifiable, Equatable, Defaults.Serializable {
    let id: UUID
    let text: String
    let isDone: Bool
}

extension Defaults.Keys {
    static let showNotes = Key<Bool>("showNotes", default: true)
    static let showNoteText = Key<Bool>("showNoteText", default: true)
    static let showNoteTasks = Key<Bool>("showNoteTasks", default: true)
    // Communes à tous les profils : changer de profil ne change pas ce qu'on a écrit.
    static let noteText = Key<String>("noteText", default: "")
    static let noteTasks = Key<[NoteTask]>("noteTasks", default: [])
}

@MainActor
@Observable
final class NotesStore {
    static let shared = NotesStore()

    var text: String = Defaults[.noteText] {
        didSet { if text != oldValue { Defaults[.noteText] = text } }
    }

    private(set) var tasks: [NoteTask] = Defaults[.noteTasks] {
        didSet { Defaults[.noteTasks] = tasks }
    }

    let undo = RemovalUndo()

    var remaining: Int { tasks.count { !$0.isDone } }

    /// Faux si le texte est vide : le champ garde alors le clavier sans rien ajouter.
    @discardableResult
    func add(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        tasks = tasks + [NoteTask(id: UUID(), text: trimmed, isDone: false)]
        return true
    }

    func toggle(_ task: NoteTask) {
        tasks = tasks.map { $0.id == task.id ? NoteTask(id: $0.id, text: $0.text, isDone: !$0.isDone) : $0 }
    }

    func remove(_ task: NoteTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks = tasks.filter { $0.id != task.id }
        undo.offer { [weak self] in
            guard let self, !self.tasks.contains(where: { $0.id == task.id }) else { return }
            var updated = self.tasks
            updated.insert(task, at: min(index, updated.count))
            self.tasks = updated
        }
    }
}
