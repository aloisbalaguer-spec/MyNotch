//
//  SnapPreview.swift
//  MyNotch
//
//  L'aperçu d'une zone, posé sur l'écran. Il laisse passer la souris.
//

import AppKit
import Defaults
import SwiftUI

@MainActor
@Observable
private final class SnapPreviewModel {
    /// Dans l'écran, origine en haut à gauche.
    var frame = CGRect.zero
    var isShown = false
}

@MainActor
final class SnapPreview {
    private let model = SnapPreviewModel()
    private var panel: NSPanel?
    private var hiding: Task<Void, Never>?

    /// `frame` en coordonnées d'AppKit.
    func show(_ frame: CGRect, on screen: NSScreen) {
        hiding?.cancel()
        let panel = panel ?? makePanel()
        self.panel = panel
        if panel.frame != screen.frame { panel.setFrame(screen.frame, display: true) }
        let local = CGRect(
            x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
        if model.isShown {
            withAnimation(animation) { model.frame = local }
        } else {
            model.frame = local
            withAnimation(animation) { model.isShown = true }
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        guard model.isShown else { return }
        withAnimation(animation) { model.isShown = false }
        hiding = Task {
            try? await Task.sleep(for: .seconds(0.3))
            if !Task.isCancelled { panel?.orderOut(nil) }
        }
    }

    private var animation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .timingCurve(0.22, 0.8, 0.24, 1, duration: 0.26)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        // Au-dessus des fenêtres, sous l'encoche.
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: SnapPreviewView(model: model))
        return panel
    }
}

private struct SnapPreviewView: View {
    let model: SnapPreviewModel
    @Default(.notchAccent) private var accent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.block, style: .continuous)
        ZStack(alignment: .topLeading) {
            Color.clear
            shape.fill(accent.color.opacity(0.26))
                .overlay { shape.strokeBorder(accent.color.opacity(0.9), lineWidth: 2) }
                .frame(width: model.frame.width, height: model.frame.height)
                .offset(x: model.frame.minX, y: model.frame.minY)
                .opacity(model.isShown ? 1 : 0)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
