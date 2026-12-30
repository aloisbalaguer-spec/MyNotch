//
//  SettingsWindowController.swift
//  boringNotch
//
//  Created by Alexander on 2025-06-14.
//

import AppKit
import SwiftUI
import Defaults
import Sparkle

class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()
    static let frameName = "MyNotchSettings"
    private var updaterController: SPUStandardUpdaterController?
    /// Le mouvement de la fenêtre ouverte.
    private(set) var motion = SettingsMotion()
    
    private init() {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: SettingsScale.baseWindow),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        
        super.init(window: window)
        
        setupWindow()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func setUpdaterController(_ controller: SPUStandardUpdaterController) {
        self.updaterController = controller
    }
    
    private func setupWindow() {
        guard let window = window else { return }
        
        window.title = "MyNotch Settings"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.isMovableByWindowBackground = true
        
        // Make it behave like a regular app window with proper Spaces support
        window.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
        
        // Ensure proper window behavior
        window.hidesOnDeactivate = false
        window.isExcludedFromWindowsMenu = false
        
        // Configure window to be a standard document-style window
        window.isRestorable = true
        window.identifier = NSUserInterfaceItemIdentifier("MyNotchSettingsWindow")
        // La fenêtre se rouvre à la dernière taille choisie.
        window.setFrameAutosaveName(Self.frameName)
        
        // Handle window closing
        window.delegate = self
    }
    
    /// `module` : onglet dont la page doit s'ouvrir.
    func showWindow(on module: NotchViews? = nil) {
        // Set app to regular mode first
        NSApp.setActivationPolicy(.regular)
        
        // If window is already visible, bring it to front properly
        if window?.isVisible == true {
            NSApp.activate(ignoringOtherApps: true)
            window?.orderFrontRegardless()
            window?.makeKeyAndOrderFront(nil)
            open(module)
            return
        }
        
        // Contenu créé à l'ouverture et libéré à la fermeture : rien ne tourne fenêtre fermée.
        motion = SettingsMotion()
        let settings = NSHostingView(rootView: SettingsView(updaterController: updaterController, motion: motion))
        // Dans une vue simple : posé directement sur la fenêtre, SwiftUI la redimensionne et ajoute la barre de titre à chaque fois.
        settings.sizingOptions = []
        settings.autoresizingMask = [.width, .height]
        let content = NSView(frame: NSRect(origin: .zero, size: window?.contentLayoutRect.size ?? SettingsScale.baseWindow))
        settings.frame = content.bounds
        content.addSubview(settings)
        window?.contentView = content
        window?.contentMinSize = SettingsScale.minimumWindow
        
        // Show the window with proper ordering
        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        window?.center()
        
        // Activate the app and ensure window gets focus
        NSApp.activate(ignoringOtherApps: true)
        
        open(module)

        // Force window to front after activation
        DispatchQueue.main.async { [weak self] in
            self?.window?.makeKeyAndOrderFront(nil)
        }
    }
    
    private func open(_ module: NotchViews?) {
        guard let module else { return }
        SettingsView.show(module)
        motion.open(.page(for: module))
    }

    override func close() {
        super.close()
        relinquishFocus()
    }
    
    private func relinquishFocus() {
        window?.orderOut(nil)
        window?.contentView = nil
        
        // Set app back to accessory mode immediately
        NSApp.setActivationPolicy(.accessory)
    }
}

extension SettingsWindowController: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        relinquishFocus()
    }
    
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        return true
    }
    
    func windowDidBecomeKey(_ notification: Notification) {
        // Ensure app is in regular mode when window becomes key
        NSApp.setActivationPolicy(.regular)
    }
    
    func windowDidResignKey(_ notification: Notification) {
    }
    
}
