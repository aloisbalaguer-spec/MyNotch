//
//  NotchKeyboard.swift
//  MyNotch
//
//  L'encoche ne prend le clavier que pour l'accueil et les notes, puis le rend à l'app de devant.
//

import AppKit

@MainActor
enum NotchKeyboard {
    /// Panneaux de notes ouverts : eux seuls donnent droit au clavier, avec l'accueil.
    static var notePanes = 0

    static var isAvailable: Bool {
        Welcome.shared.isRunning || (notePanes > 0 && BoringViewCoordinator.shared.currentView == .notes)
    }

    static func take(screenUUID: String?) {
        let windows = NSApp.windows.filter { $0 is BoringNotchSkyLightWindow && $0.isVisible }
        (windows.first { $0.screen?.displayUUID == screenUUID } ?? windows.first)?.makeKey()
    }

    static func release() {
        for window in NSApp.windows where window is BoringNotchSkyLightWindow && window.isKeyWindow {
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
    }
}
