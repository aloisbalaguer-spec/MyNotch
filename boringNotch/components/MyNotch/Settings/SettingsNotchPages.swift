//
//  SettingsNotchPages.swift
//  MyNotch
//
//  Pages Style, Barre d'onglets, Encoche fermée, Batterie et boutons, Gestes et Profils.
//

import AVFoundation
import Defaults
import SwiftUI

// MARK: - Style

struct StylePage: View {
    @Default(.panelSize) private var panelSize
    @Default(.notchAccent) private var notchAccent
    @Default(.openNotchGlass) private var openNotchGlass
    @Default(.openNotchClarity) private var openNotchClarity

    var body: some View {
        SettingsCard {
            SettingsRow("Panel size", selection: $panelSize, label: \.label)
            SettingsToggle(
                "Glass notch", detail: OpenNotchGlass.isSupported ? "The open notch and announcements" : "Needs macOS 26",
                key: .openNotchGlass
            )
            .disabled(!OpenNotchGlass.isSupported)
            PercentSlider(title: "Glass transparency", detail: "At 0 %, the glass blurs what is behind", value: $openNotchClarity)
                .disabled(!openNotchGlass || !OpenNotchGlass.isSupported)
                .opacity(openNotchGlass && OpenNotchGlass.isSupported ? 1 : 0.45)
            SettingsRow(title: "Accent color", detail: "Each module can have its own") {
                AccentDots(selection: notchAccent) { if let accent = $0 { notchAccent = accent } }
            }
        }
        MoreOptions(count: 2) {
            SettingsToggle("Large rounded corners", key: .cornerRadiusScaling)
            SettingsToggle("Shadow", key: .enableShadow)
        }
    }
}

/// Un réglage de 0 à 100 %.
private struct PercentSlider: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @Binding var value: Double

    var body: some View {
        SettingsSlider(
            title: title, detail: detail, value: Binding(get: { CGFloat(value) }, set: { value = Double($0) }),
            range: 0...1, step: 0.05, valueText: "\(Int((value * 100).rounded())) %")
    }
}

// MARK: - Barre d'onglets

/// Affiche ou masque un onglet.
struct ModuleToggle: View {
    let module: NotchViews
    /// Redessine l'interrupteur quand un onglet est affiché ou masqué ailleurs.
    @EnabledModules private var enabledModules

    var body: some View {
        Toggle(isOn: Binding(get: { enabledModules.contains(module) }, set: module.setShown)) { Text(module.label) }
            .labelsHidden().toggleStyle(.switch).scaledControl()
    }
}

struct TabBarPage: View {
    let onOpen: (SettingsPage) -> Void

    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.glassClarity) private var glassClarity
    @Default(.glassTint) private var glassTint
    @Default(.tabIconColor) private var tabIconColor
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    /// Le verre et ses icônes n'existent que sous l'encoche.
    private var isGlass: Bool { tabBarStyle == .bottom }

    var body: some View {
        SettingsCard {
            SettingsRow("Tab bar", selection: $tabBarStyle, label: \.label)
            PercentSlider(
                title: "Transparency", detail: "Of the bar and of announcements under the notch", value: $glassClarity)
            PercentSlider(title: "Black", detail: "Darkens the glass", value: $glassTint)
        }
        SettingsCard {
            SettingsTitle("Tabs shown")
            TabStrip(onOpen: onOpen).scaledPadding(.vertical, 12)
        }
        MoreOptions(count: 2) {
            SettingsRow(title: "Icon color") {
                AccentDots(selection: tabIconColor) { if let color = $0 { tabIconColor = color } }
            }
            .disabled(!isGlass).opacity(isGlass ? 1 : 0.45)
            SettingsSwitch(
                title: "Reopen on the last tab", detail: "Otherwise: music if it is playing, then a running timer, then calendar",
                isOn: $coordinator.openLastTabByDefault)
        }
    }
}

// MARK: - Batterie et boutons

struct HeaderPage: View {
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.showMirror) private var showMirror
    @Default(.mirrorShape) private var mirrorShape

    private var hasCamera: Bool { AVCaptureDevice.default(for: .video) != nil }

    var body: some View {
        SettingsCard {
            SettingsToggle("Battery", key: .showBatteryIndicator)
            SettingsToggle("Battery percentage", key: .showBatteryPercentage).disabled(!showBatteryIndicator)
        }
        MoreOptions(count: showMirror ? 4 : 3) {
            SettingsToggle("Charging icon", key: .showPowerStatusIcons).disabled(!showBatteryIndicator)
            SettingsToggle("Settings button", key: .settingsIconInNotch)
            SettingsSwitch(
                title: "Mirror", detail: hasCamera ? "A button shows the camera" : "No camera found",
                isOn: $showMirror
            )
            .disabled(!hasCamera)
            if showMirror {
                SettingsRow(title: "Mirror shape") {
                    SlidingSegment(
                        items: [SegmentOption(MirrorShapeEnum.rectangle, "Square"), SegmentOption(.circle, "Circle")],
                        selection: mirrorShape
                    ) { mirrorShape = $0 }
                }
            }
        }
    }
}

// MARK: - Fermée

struct ClosedPage: View {
    @Default(.closedLeftSlot) private var left
    @Default(.closedRightSlot) private var right
    @Default(.enableSneakPeek) private var enableSneakPeek
    @Default(.waitInterval) private var waitInterval
    @Default(.hideNotchOption) private var hideNotchOption
    @Default(.notchHeightMode) private var notchHeightMode
    @Default(.notchHeight) private var notchHeight
    @Default(.nonNotchHeightMode) private var nonNotchHeightMode
    @Default(.nonNotchHeight) private var nonNotchHeight
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    private var extraCount: Int {
        7 + (notchHeightMode == .custom ? 1 : 0) + (nonNotchHeightMode == .custom ? 1 : 0)
    }

    var body: some View {
        SettingsCard {
            slot("On the left", $left)
            slot("On the right", $right)
            SettingsToggle(
                "Adapt to what is happening", detail: "A running timer, then waiting files, take these places",
                key: .closedNotchAdapts)
            SettingsSwitch(
                title: "Show the current track", detail: "Artwork and visualizer",
                isOn: $coordinator.musicLiveActivityEnabled)
        }
        MoreOptions(count: extraCount) {
            SettingsRow(title: "Hide after pausing") {
                Stepper(value: $waitInterval, in: 0...10, step: 1) {
                    Text("\(Int(waitInterval)) s").scaledFont(TextSize.body, isMonospaced: true)
                }
                .scaledControl()
            }
            SettingsSwitch(title: "Announce track changes", isOn: $enableSneakPeek)
            SettingsToggle("Animated face when nothing is shown", key: .showNotHumanFace)
            heights
        }
        .onChange(of: [notchHeight, nonNotchHeight]) { refreshNotch() }
        .onChange(of: [notchHeightMode, nonNotchHeightMode]) { refreshNotch() }
    }

    @ViewBuilder
    private var heights: some View {
        heightRow("Height with a notch", mode: $notchHeightMode)
        if notchHeightMode == .custom {
            SettingsSlider(
                title: "Custom height", value: $notchHeight, range: 15...45, step: 1,
                valueText: "\(Int(notchHeight)) pt")
        }
        heightRow("Height without a notch", mode: $nonNotchHeightMode)
        if nonNotchHeightMode == .custom {
            SettingsSlider(
                title: "Custom height", value: $nonNotchHeight, range: 0...40, step: 1,
                valueText: "\(Int(nonNotchHeight)) pt")
        }
        SettingsToggle("Fill the menu bar height", key: .hideTitleBar)
        SettingsMenu(title: "In full screen", selection: $hideNotchOption) {
            Text("Hide for all apps").tag(HideNotchOption.always)
            Text("Hide for media app only").tag(HideNotchOption.nowPlayingOnly)
            Text("Never hide").tag(HideNotchOption.never)
        }
    }

    private func slot(_ title: LocalizedStringKey, _ selection: Binding<ClosedSlot>) -> some View {
        SettingsMenu(title: title, selection: selection) {
            ForEach(ClosedSlot.allCases) { Text($0.label).tag($0) }
        }
    }

    private func heightRow(_ title: LocalizedStringKey, mode: Binding<WindowHeightMode>) -> some View {
        SettingsMenu(title: title, selection: mode) {
            Text("Real notch").tag(WindowHeightMode.matchRealNotchSize)
            Text("Menu bar").tag(WindowHeightMode.matchMenuBar)
            Text("Custom").tag(WindowHeightMode.custom)
        }
    }

    private func refreshNotch() {
        NotificationCenter.default.post(name: .notchHeightChanged, object: nil)
    }
}

// MARK: - Gestes

struct GesturesPage: View {
    @Default(.openNotchOnHover) private var openNotchOnHover
    @Default(.minimumHoverDuration) private var minimumHoverDuration
    @Default(.enableGestures) private var enableGestures
    @Default(.gestureSensitivity) private var gestureSensitivity
    @Default(.settingsSoftness) private var softness

    var body: some View {
        SettingsCard {
            SettingsSwitch(title: "Open on hover", detail: "Otherwise, on click", isOn: $openNotchOnHover)
            SettingsSlider(
                title: "Hover delay",
                value: Binding(get: { CGFloat(minimumHoverDuration) }, set: { minimumHoverDuration = Double($0) }),
                range: 0...1, step: 0.1,
                valueText: minimumHoverDuration.formatted(.number.precision(.fractionLength(1))) + " s"
            )
            .disabled(!openNotchOnHover)
            SettingsToggle("Two fingers in the notch", detail: "Switches tabs", key: .swipeBetweenTabs)
            SettingsSwitch(
                title: "Swipe down to open", detail: "Two fingers on the closed notch", isOn: $enableGestures)
        }
        MoreOptions(count: 8) {
            Group {
                SettingsToggle("Swipe up to close", key: .closeGestureEnabled)
                SettingsRow(title: "Sensitivity") {
                    SlidingSegment(
                        items: [SegmentOption(CGFloat(300), "Low"), SegmentOption(200, "Medium"), SegmentOption(100, "High")],
                        selection: gestureSensitivity
                    ) { gestureSensitivity = $0 }
                }
            }
            .disabled(!enableGestures)
            SettingsToggle("Haptic feedback", key: .enableHaptics)
            SettingsTitle("Motion in settings")
            SettingsToggle(
                "Two fingers in settings", detail: "To the right, back to the tiles", key: .swipeBetweenSettings)
            SettingsRow("Scroll smoothness", selection: $softness, label: \.label)
            SettingsToggle("Fade at top and bottom", detail: "Rows fade at the edges", key: .settingsEdgeFade)
            SettingsToggle("Progressive appearance", detail: "Rows rise as they enter", key: .settingsRowAppear)
            SettingsToggle(
                "Shrinking preview", detail: "The notch gets smaller as you scroll down",
                key: .settingsPreviewShrink)
        }
    }
}

// MARK: - Profils

struct ProfilesPage: View {
    @Default(.notchProfiles) private var profiles
    @Default(.activeProfileID) private var activeProfileID

    var body: some View {
        SettingsCard { ProfileScheduleSection() }
        SettingsCard {
            ForEach(profiles) { profile in
                ProfileRow(profile: profile, isActive: profile.id == activeProfileID)
            }
            SettingsRow(title: "New profile", detail: "Each setting changes the active profile") {
                NotchCapsuleButton(title: "Duplicate the active profile") { NotchProfiles.duplicateActive() }
            }
        }
        MoreOptions(count: 2) {
            SettingsToggle(
                "Profile button in the notch", detail: "One click switches to the next one",
                key: .profileButtonInNotch)
            SettingsRow(
                title: "Focus modes",
                detail: "In System Settings, open Focus, choose a mode, then add the MyNotch filter"
            ) {
                NotchCapsuleButton(title: "Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }
}

private struct ProfileRow: View {
    let profile: NotchProfile
    let isActive: Bool
    @State private var name = ""
    @State private var isConfirmingDeletion = false
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(NotchProfile.icons, id: \.self) { icon in
                    Button { NotchProfiles.update(profile.id, icon: icon) } label: { Image(systemName: icon) }
                }
            } label: {
                Image(systemName: profile.icon)
                    .scaledFont(TextSize.title, weight: .semibold)
                    .foregroundStyle(.tint)
                    .scaledFrame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: Radius.small).fill(.tint.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Icon"))
            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                .scaledFont(TextSize.title, weight: .medium)
                .focused($isEditing)
                .onSubmit { isEditing = false }
                .scaledFrame(maxWidth: 260)
            Spacer()
            if isActive {
                SettingsChip(title: Text("Active"), isOn: true) {}.allowsHitTesting(false)
            } else {
                NotchIconButton(
                    icon: "trash", label: "Delete", diameter: 28, iconSize: TextSize.body, tint: NotchTheme.secondary
                ) { isConfirmingDeletion = true }
                NotchCapsuleButton(title: "Activate") { NotchProfiles.activate(profile.id) }
            }
        }
        .scaledFrame(minHeight: SettingsStyle.rowHeight)
        .overlay(alignment: .bottom) { SettingsStyle.line.frame(height: 1) }
        .onAppear { name = profile.name }
        .onChange(of: isEditing) { if !isEditing { rename() } }
        .confirmationDialog(Text("Delete “\(profile.name)”?"), isPresented: $isConfirmingDeletion) {
            Button("Delete", role: .destructive) { NotchProfiles.delete(profile.id) }
        }
    }

    private func rename() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return name = profile.name }
        name = trimmed
        if trimmed != profile.name { NotchProfiles.update(profile.id, name: trimmed) }
    }
}
