//
//  RemovalUndo.swift
//  MyNotch
//
//  Quelques secondes pour revenir sur une suppression.
//

import SwiftUI

@MainActor
@Observable
final class RemovalUndo {
    private(set) var isOffered = false

    @ObservationIgnored private var restore: (() -> Void)?
    @ObservationIgnored private var expiry: Task<Void, Never>?

    static let delay: Duration = .seconds(5)

    /// Une nouvelle suppression remplace la précédente.
    func offer(_ restore: @escaping () -> Void) {
        self.restore = restore
        isOffered = true
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: Self.delay)
            if !Task.isCancelled { self?.forget() }
        }
    }

    func undo() {
        restore?()
        forget()
    }

    func forget() {
        expiry?.cancel()
        restore = nil
        isOffered = false
    }
}

/// « Tâche supprimée · Annuler », en bas du panneau.
struct UndoBanner: ViewModifier {
    let undo: RemovalUndo
    let message: LocalizedStringKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if undo.isOffered {
                HStack(spacing: 10) {
                    Text(message).font(.system(size: TextSize.body))
                    Button { undo.undo() } label: {
                        Text("Undo").font(.system(size: TextSize.body, weight: .semibold)).foregroundStyle(.tint)
                            .frame(height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(NotchPressStyle())
                }
                .padding(.horizontal, 15).frame(height: 32)
                .background(Capsule().fill(Color(rgb: 0x2C2D35)))
                .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 8)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: undo.isOffered)
    }
}

extension View {
    func undoBanner(_ undo: RemovalUndo, _ message: LocalizedStringKey) -> some View {
        modifier(UndoBanner(undo: undo, message: message))
    }
}
