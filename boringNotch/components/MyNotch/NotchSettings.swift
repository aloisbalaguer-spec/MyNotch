//
//  NotchSettings.swift
//  MyNotch
//
//  ponytail: page provisoire pour essayer la nouvelle encoche ; plafond = formulaire simple,
//  remplacée par les réglages avec aperçu en direct (étape 3).
//

import Defaults
import SwiftUI

struct NotchSettings: View {
    @Default(.tabBarStyle) private var tabBarStyle
    @Default(.musicLayout) private var musicLayout
    @Default(.panelSize) private var panelSize
    @Default(.notchAccent) private var notchAccent
    @Default(.moduleAccents) private var moduleAccents
    @Default(.closedLeftSlot) private var closedLeftSlot
    @Default(.closedRightSlot) private var closedRightSlot

    var body: some View {
        Form {
            Section {
                picker("Tab bar", selection: $tabBarStyle, label: \.label)
                picker("Panel size", selection: $panelSize, label: \.label)
                Defaults.Toggle(key: .swipeBetweenTabs) { Text("Swipe between tabs with two fingers") }
            } header: {
                Text("Open notch")
            }
            Section {
                picker("Music player", selection: $musicLayout, label: \.label)
                Defaults.Toggle(key: .showAlbumName) { Text("Show album") }
                Defaults.Toggle(key: .showTrackTime) { Text("Show track time") }
            } header: {
                Text("Music")
            }
            Section {
                picker("On the left", selection: $closedLeftSlot, label: \.label)
                picker("On the right", selection: $closedRightSlot, label: \.label)
            } header: {
                Text("Closed notch")
            }
            Section {
                picker("Accent color", selection: $notchAccent, label: \.label)
                ForEach(NotchViews.allCases) { module in
                    Picker(module.label, selection: moduleAccent(module)) {
                        Text("Same as accent").tag(NotchAccent?.none)
                        ForEach(NotchAccent.allCases) { Text($0.label).tag(NotchAccent?.some($0)) }
                    }
                }
            } header: {
                Text("Colors")
            }
        }
        .navigationTitle("Notch")
        // La zone de dépôt suit la taille du panneau.
        .onChange(of: panelSize) { refreshNotch() }
        .onChange(of: tabBarStyle) { refreshNotch() }
    }

    private func refreshNotch() {
        NotificationCenter.default.post(name: Notification.Name.notchHeightChanged, object: nil)
    }

    private func moduleAccent(_ module: NotchViews) -> Binding<NotchAccent?> {
        Binding(
            get: { moduleAccents[module.rawValue] },
            set: { newValue in
                var updated = moduleAccents
                updated[module.rawValue] = newValue
                moduleAccents = updated
            })
    }

    private func picker<Option: Hashable & Identifiable & CaseIterable>(
        _ title: LocalizedStringKey, selection: Binding<Option>, label: @escaping (Option) -> LocalizedStringKey
    ) -> some View where Option.AllCases: RandomAccessCollection {
        Picker(title, selection: selection) {
            ForEach(Option.allCases) { Text(label($0)).tag($0) }
        }
    }
}
