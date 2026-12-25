//
//  SettingsSystemPages.swift
//  MyNotch
//
//  Pages Annonces et Général.
//

import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import Sparkle
import SwiftUI

// MARK: - Annonces

struct AlertsPage: View {
    @Default(.hudReplacement) private var hudReplacement
    @Default(.inlineHUD) private var inlineHUD
    @Default(.enableGradient) private var enableGradient
    @Default(.optionKeyAction) private var optionKeyAction
    @Default(.showOpenNotchHUD) private var showOpenNotchHUD
    @State private var isAccessibilityAuthorized = false

    var body: some View {
        SettingsToggle("Charger plugged or unplugged", key: .showPowerStatusNotifications)
        SettingsToggle("Bluetooth device connected", key: .showBluetoothNotice)
        SettingsToggle("Timer finished", detail: "Timer and Pomodoro", key: .showTimerNotice)
        SettingsRow(title: "Volume and brightness", detail: "Replaces the macOS display") {
            if isAccessibilityAuthorized {
                Toggle("Volume and brightness", isOn: $hudReplacement).labelsHidden().toggleStyle(.switch)
            } else {
                NotchCapsuleButton(title: "Allow accessibility") {
                    XPCHelperClient.shared.requestAccessibilityAuthorization()
                }
            }
        }
        Group {
            SettingsTitle("Appearance")
            SettingsRow(title: "Closed notch") {
                SlidingSegment(items: [SegmentOption(false, "Under the notch"), SegmentOption(true, "On both sides")], selection: inlineHUD) {
                    inlineHUD = $0
                    if $0 {
                        Defaults[.systemEventIndicatorShadow] = false
                        enableGradient = false
                    }
                }
            }
            SettingsToggle("Percentage, closed notch", key: .showClosedNotchHUDPercentage)
            SettingsToggle("Show in the open notch", key: .showOpenNotchHUD)
            SettingsToggle("Percentage, open notch", key: .showOpenNotchHUDPercentage)
                .disabled(!showOpenNotchHUD)
            SettingsRow(title: "Bar style") {
                SlidingSegment(items: [SegmentOption(false, "Plain"), SegmentOption(true, "Gradient")], selection: enableGradient) {
                    enableGradient = $0
                }
            }
            SettingsToggle("Glow", key: .systemEventIndicatorShadow)
            SettingsToggle("Accent color", key: .systemEventIndicatorUseAccent)
            SettingsMenu(title: "With the Option key", selection: $optionKeyAction) {
                ForEach(OptionKeyAction.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
            }
        }
        .disabled(!hudReplacement)
        .opacity(hudReplacement ? 1 : 0.45)
        .task { isAccessibilityAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized() }
        .onAppear { XPCHelperClient.shared.startMonitoringAccessibilityAuthorization() }
        .onDisappear { XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { note in
            if let granted = note.userInfo?["granted"] as? Bool { isAccessibilityAuthorized = granted }
        }
    }
}

// MARK: - Général

/// L'état vient de macOS et coûte plusieurs millisecondes : lu à part puis gardé, jamais pendant un affichage.
private struct LoginRow: View {
    @State private var isEnabled = false

    var body: some View {
        SettingsSwitch(title: "Open MyNotch at login", isOn: Binding(get: { isEnabled }, set: change))
            .task { await refresh() }
            // On peut aussi le changer dans les Réglages Système, puis revenir ici.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await refresh() }
            }
    }

    private func change(_ isOn: Bool) {
        LaunchAtLogin.isEnabled = isOn
        isEnabled = LaunchAtLogin.isEnabled
    }

    private func refresh() async {
        isEnabled = await Task.detached { LaunchAtLogin.isEnabled }.value
    }
}

struct GeneralPage: View {
    let updater: SPUUpdater?

    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Default(.showOnAllDisplays) private var showOnAllDisplays
    @Default(.automaticallySwitchDisplay) private var automaticallySwitchDisplay
    @State private var screens = Self.currentScreens()

    private static func currentScreens() -> [(uuid: String, name: String)] {
        NSScreen.screens.compactMap { screen in screen.displayUUID.map { ($0, screen.localizedName) } }
    }

    var body: some View {
        LoginRow()
        SettingsToggle("Menu bar icon", key: .menubarIcon)

        SettingsTitle("Shortcuts")
        SettingsRow(title: "Open or close the notch") { KeyboardShortcuts.Recorder(for: .toggleNotchOpen) }
        SettingsRow(title: "Show the current track", detail: "Under the notch, for a few seconds") {
            KeyboardShortcuts.Recorder(for: .toggleSneakPeek)
        }

        SettingsTitle("Displays")
        SettingsSwitch(title: "On all displays", isOn: $showOnAllDisplays)
            .onChange(of: showOnAllDisplays) {
                NotificationCenter.default.post(name: .showOnAllDisplaysChanged, object: nil)
            }
        Group {
            SettingsMenu(title: "Preferred display", selection: $coordinator.preferredScreenUUID) {
                ForEach(screens, id: \.uuid) { Text(verbatim: $0.name).tag($0.uuid as String?) }
            }
            SettingsSwitch(title: "Follow the main display", isOn: $automaticallySwitchDisplay)
                .onChange(of: automaticallySwitchDisplay) {
                    NotificationCenter.default.post(name: .automaticallySwitchDisplayChanged, object: nil)
                }
        }
        .disabled(showOnAllDisplays)
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
        ) { _ in screens = Self.currentScreens() }
        SettingsToggle("On the lock screen", key: .showOnLockScreen)
        SettingsToggle("Hide from screen recordings", key: .hideFromScreenRecording)

        if let updater { UpdaterSettingsView(updater: updater) }

        SettingsTitle("About")
        SettingsRow(title: "MyNotch", detail: "Based on Boring Notch by TheBoredTeam, GPL-3.0 license") {
            Text(verbatim: appVersion).font(.system(size: 13)).foregroundStyle(NotchTheme.secondary)
        }
        SettingsRow(title: "Source code and licenses") {
            NotchCapsuleButton(title: "Open on GitHub") {
                if let url = URL(string: "https://github.com/aloisbalaguer-spec/MyNotch") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        SettingsRow(title: "Original project") {
            NotchCapsuleButton(title: "Open on GitHub") {
                if let url = URL(string: "https://github.com/TheBoredTeam/boring.notch") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        SettingsRow(title: "Quit MyNotch") {
            NotchCapsuleButton(title: "Quit") { NSApp.terminate(nil) }
        }
    }
}
