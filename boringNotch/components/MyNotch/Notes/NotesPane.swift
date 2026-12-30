//
//  NotesPane.swift
//  MyNotch
//
//  Carnet : le texte libre à gauche, les choses à faire à droite.
//

import Defaults
import SwiftUI

struct NotesPane: View {
    private enum Field { case text, task }

    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Environment(\.notchScale) private var scale
    @Environment(\.isNotchPreview) private var isPreview
    @Default(.showNoteText) private var showText
    @Default(.showNoteTasks) private var showTasks
    @FocusState private var focus: Field?
    @State private var draft = ""

    private let store = NotesStore.shared

    var body: some View {
        HStack(spacing: 16 * scale) {
            if showText || !showTasks { editor }
            if showTasks { list }
        }
        .undoBanner(store.undo, "Task deleted")
        .onHover { vm.isHoveringCalendar = $0 }
        .onChange(of: focus) { focusChanged() }
        .onChange(of: coordinator.currentView) { if coordinator.currentView != .notes { focus = nil } }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
            // Un clic dans une autre app termine la saisie.
            if note.object is BoringNotchSkyLightWindow { focus = nil }
        }
        .onAppear { if !isPreview { NotchKeyboard.notePanes += 1 } }
        .onDisappear {
            guard !isPreview else { return }
            NotchKeyboard.notePanes -= 1
            vm.isHoveringCalendar = false
            endEditing()
        }
    }

    private var editor: some View {
        @Bindable var store = store
        let isSample = isPreview && store.text.isEmpty
        return TextEditor(text: isSample ? .constant(String(localized: "Open the talk with the demo, then the figures.")) : $store.text)
            .focused($focus, equals: .text)
            .onKeyPress(.escape, action: stop)
            .font(.system(size: TextSize.title * scale))
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .padding(.horizontal, 9 * scale).padding(.vertical, 12 * scale)
            .overlay(alignment: .topLeading) {
                if store.text.isEmpty, !isSample {
                    VStack(alignment: .leading, spacing: 4 * scale) {
                        Text("Write a note").font(.system(size: TextSize.title * scale))
                        Text("An idea, a list, a number. It is saved by itself, on this Mac.")
                            .font(.system(size: TextSize.body * scale)).opacity(0.75)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(NotchTheme.secondary)
                        .padding(.horizontal, 14 * scale).padding(.vertical, 12 * scale)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background(RoundedRectangle(cornerRadius: Radius.block * scale, style: .continuous).fill(.white.opacity(focus == .text ? 0.12 : 0.08)))
            .animation(.easeOut(duration: 0.18), value: focus)
            .accessibilityLabel(Text("Note"))
    }

    private var tasks: [NoteTask] {
        guard isPreview, store.tasks.isEmpty else { return store.tasks }
        return [
            NoteTask(id: Self.sampleIDs[0], text: String(localized: "Proofread the report"), isDone: true),
            NoteTask(id: Self.sampleIDs[1], text: String(localized: "Train tickets"), isDone: false),
        ]
    }

    private static let sampleIDs = [UUID(), UUID()]

    private var list: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 2 * scale) {
                    ForEach(tasks) { TaskRow(task: $0, scale: scale) }
                    TextField(text: $draft, prompt: Text("Add a task").foregroundStyle(NotchTheme.secondary)) { Text("Add a task") }
                        .textFieldStyle(.plain)
                        .focused($focus, equals: .task)
                        .onKeyPress(.escape, action: stop)
                        .onSubmit {
                            if store.add(draft) { draft = "" }
                            focus = .task
                            reader.scrollTo("add", anchor: .bottom)
                        }
                        .font(.system(size: TextSize.title * scale))
                        .padding(.leading, 30 * scale)
                        .frame(height: 30 * scale)
                        .id("add")
                    if tasks.isEmpty {
                        Text("Type a task, then Return. Check it off when it is done.")
                            .font(.system(size: TextSize.body * scale)).foregroundStyle(NotchTheme.secondary).opacity(0.75)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 30 * scale)
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .frame(maxWidth: .infinity)
    }

    private func stop() -> KeyPress.Result {
        focus = nil
        return .handled
    }

    private func focusChanged() {
        guard !isPreview else { return }
        if focus != nil {
            vm.isEditingNote = true
            NotchKeyboard.take(screenUUID: vm.screenUUID)
        } else {
            // D'un champ à l'autre, le focus est un instant à vide.
            Task { if focus == nil { endEditing() } }
        }
    }

    private func endEditing() {
        guard vm.isEditingNote else { return }
        vm.isEditingNote = false
        NotchKeyboard.release()
    }
}

private struct TaskRow: View {
    let task: NoteTask
    let scale: CGFloat
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10 * scale) {
            Button { withAnimation(.easeOut(duration: 0.2)) { NotesStore.shared.toggle(task) } } label: {
                HStack(spacing: 10 * scale) {
                    Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: TextSize.title * scale))
                        .foregroundStyle(task.isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(NotchTheme.secondary))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 20 * scale)
                    Text(verbatim: task.text).font(.system(size: TextSize.title * scale)).lineLimit(1)
                        .strikethrough(task.isDone).opacity(task.isDone ? 0.5 : 1)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: task.text))
            .accessibilityAddTraits(task.isDone ? .isSelected : [])
            NotchIconButton(icon: "xmark", label: "Delete", diameter: 22 * scale, iconSize: TextSize.caption * scale, tint: NotchTheme.secondary) {
                withAnimation(.easeOut(duration: 0.2)) { NotesStore.shared.remove(task) }
            }
            .opacity(isHovering ? 1 : 0)
        }
        .frame(height: 30 * scale)
        .onHover { isHovering = $0 }
    }
}

/// Encoche fermée : ce qu'il reste à faire.
struct NotesSlot: View {
    let count: Int

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "checklist").font(.system(size: TextSize.caption, weight: .semibold)).foregroundStyle(NotchViews.notes.accent)
            Text("\(count) to do").font(.system(size: TextSize.body, weight: .semibold).monospacedDigit()).fixedSize()
        }
    }
}
