//
//  SettingsSearch.swift
//  MyNotch
//
//  La recherche d'un réglage : son nom, sa page, puis la ligne elle-même.
//

import SwiftUI

struct SettingsEntry: Identifiable {
    /// Le nom de la ligne, tel qu'il est écrit dans la page : c'est ainsi qu'on la retrouve.
    let key: String
    let page: SettingsPage
    /// Rangé dans « Plus d'options ».
    var isExtra = false
    /// Autres mots possibles, en français et en anglais.
    var words = ""

    var id: String { page.id + key }
    var title: LocalizedStringKey { LocalizedStringKey(key) }

    func matches(_ query: String) -> Bool {
        let text = [NSLocalizedString(key, comment: ""), key, words].joined(separator: " ")
        // Chaque mot tapé doit s'y trouver, sans tenir compte des accents ni des majuscules.
        return query.split(separator: " ").allSatisfy { text.localizedStandardContains($0) }
    }

    /// Montrées avant de taper.
    static var suggestions: [SettingsEntry] {
        ["Accent color", "Tab bar", "On the left", "Rain within the hour", "Open on hover"]
            .compactMap { key in all.first { $0.key == key } }
    }

    static let all: [SettingsEntry] =
        list(.style, ["Panel size": "taille grand petit", "Glass notch": "transparent dégradé liquide noir", "Glass transparency": "dépoli flou", "Accent color": "couleur thème"], ["Large rounded corners": "arrondi", "Shadow": "ombre"])
        + list(
            .tabBar,
            ["Tab bar": "position icônes bas", "Transparency": "verre", "Black": "verre noir", "Tabs shown": "onglets ordre afficher masquer"],
            ["Icon color": "couleur", "Reopen on the last tab": "dernier"])
        + list(
            .closed,
            ["On the left": "encoche fermée pochette", "On the right": "encoche fermée visualiseur", "Adapt to what is happening": "", "Show the current track": "musique"],
            ["Hide after pausing": "pause musique", "Announce track changes": "morceau chanson", "Animated face when nothing is shown": "visage", "Height with a notch": "hauteur", "Height without a notch": "hauteur", "Fill the menu bar height": "", "In full screen": "plein écran"])
        + list(
            .header, ["Battery": "batterie", "Battery percentage": "pourcentage"],
            ["Charging icon": "charge", "Settings button": "engrenage", "Mirror": "caméra webcam"])
        + list(
            .alerts,
            ["Upcoming event": "calendrier rendez-vous", "How long before": "minutes", "Timer finished": "", "Bluetooth device connected": "écouteurs airpods", "Charger plugged or unplugged": "charge secteur", "Low battery": "", "Rain within the hour": "météo", "Volume and brightness": "son luminosité hud"],
            ["Percentage, closed notch": "", "Show in the open notch": "", "Use the accent color": "", "With the Option key": "alt"])
        + list(
            .windows,
            ["Arrange windows": "fenêtre zone moitié quart écran snap", "Space between windows": "écart marge", "Suggest the next window": "fenêtre"], [:])
        + list(
            .gestures,
            ["Open on hover": "ouvrir survol souris", "Hover delay": "délai", "Two fingers in the notch": "trackpad glisser", "Swipe down to open": "trackpad"],
            ["Swipe up to close": "", "Sensitivity": "", "Haptic feedback": "vibration", "Two fingers in settings": "", "Scroll smoothness": "douceur défilement", "Fade at top and bottom": "", "Progressive appearance": "animation", "Shrinking preview": "animation"])
        + list(.profiles, ["Profile by time of day": "horaire heure automatique soirée", "New profile": "dupliquer"], ["Profile button in the notch": "", "Focus modes": "concentration ne pas déranger"])
        + list(
            .general, ["Open MyNotch at login": "démarrage lancer", "Menu bar icon": "", "Open or close the notch": "raccourci clavier"],
            ["On all displays": "écran moniteur", "Preferred display": "écran moniteur", "Follow the main display": "", "On the lock screen": "verrouillé", "Hide from screen recordings": "capture enregistrement", "Source code and licenses": "github", "Original project": "", "Quit MyNotch": "fermer"])
        + list(.updates, ["Install new versions": "mise à jour version nuit", "Automatically check for updates": "mise à jour version"], [:])
        + list(.module(.music), ["Details shown": "album paroles lyrics temps", "Buttons": "aléatoire favori répéter volume"], ["Music source": "spotify apple music youtube", "Color": "couleur"])
        + list(
            .module(.calendar), ["Details shown": "heure lieu rappels", "Calendars": "agenda"],
            ["Reminder lists": "rappels", "Hide all-day events": "", "Hide completed reminders": "", "Start at the next event": "", "Color": "couleur"])
        + list(
            .module(.timer), ["Tools": "minuteur chronomètre pomodoro", "Sound at the end": "son alarme"],
            ["Quick durations": "minutes", "Details shown": "tours centièmes heure de fin", "Color": "couleur"])
        + list(
            .module(.weather), ["Place": "ville lieu position", "Choose a city": "", "Details shown": "ressenti pluie vent", "Living sky": "animation"],
            ["Unit": "celsius fahrenheit degrés", "Weather data by Open-Meteo.com": "", "Color": "couleur"])
        + list(.module(.bluetooth), ["Details shown": "pourcentage nom", "Devices": "écouteurs airpods", "Color": "couleur"], [:])
        + list(
            .module(.shelf), ["Share with": "airdrop partager", "Open when a file comes near": "glisser"],
            ["Open on the shelf when it has files": "", "Copy files instead of moving them": "", "Remove from the shelf after dragging out": "", "Color": "couleur"])
        + list(.module(.apps), ["Apps shown": "raccourcis lancer", "Color": "couleur"], [:])
        + list(.module(.notes), ["What to show": "texte tâches carnet", "Color": "couleur"], [:])
        + list(
            .module(.clipboard),
            ["Access to your copies": "copier coller autoriser", "Kept copies": "effacer historique", "Announce each copy": "copié"], [:])
        + list(.module(.mac), ["Measure shown": "processeur mémoire réseau cpu ram", "Color": "couleur"], [:])
        + (MoneyApp.isInstalled
            ? list(.module(.finance), ["View shown first": "argent budget patrimoine mymoney", "Color": "couleur"], [:]) : [])

    private static func list(
        _ page: SettingsPage, _ main: KeyValuePairs<String, String>, _ extra: KeyValuePairs<String, String>
    ) -> [SettingsEntry] {
        main.map { SettingsEntry(key: $0.key, page: page, words: $0.value) }
            + extra.map { SettingsEntry(key: $0.key, page: page, isExtra: true, words: $0.value) }
    }
}

struct SearchButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").scaledFont(TextSize.caption, weight: .semibold)
                Text("Search").scaledFont(TextSize.body)
                Text(verbatim: "⌘F").scaledFont(TextSize.body).opacity(0.6)
            }
            .foregroundStyle(NotchTheme.secondary)
            .scaledPadding(.horizontal, 13).scaledFrame(height: 29)
            .background(Capsule().fill(NotchTheme.tile))
            .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
    }
}

struct SettingsSearch: View {
    let motion: SettingsMotion
    let onOpen: (SettingsPage, SettingsEntry) -> Void

    @Environment(\.settingsScale) private var scale
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var isFocused: Bool

    private var results: [SettingsEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? SettingsEntry.suggestions : SettingsEntry.all.filter { $0.matches(trimmed) }
    }

    var body: some View {
        let results = results
        ZStack(alignment: .top) {
            Rectangle().fill(.ultraThinMaterial).overlay(Color.black.opacity(0.35))
                .onTapGesture { motion.isSearching = false }
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(NotchTheme.secondary)
                    TextField("Search a setting", text: $query)
                        .textFieldStyle(.plain)
                        .focused($isFocused)
                        .onSubmit { if results.indices.contains(selection) { choose(results[selection]) } }
                        .onKeyPress(.downArrow) { move(1, results.count) }
                        .onKeyPress(.upArrow) { move(-1, results.count) }
                }
                .scaledFont(TextSize.large)
                .scaledPadding(.horizontal, 18).scaledFrame(height: 56)
                SettingsStyle.line.frame(height: 1)
                if results.isEmpty {
                    Text("No setting found").foregroundStyle(NotchTheme.secondary).scaledFrame(height: 72)
                } else {
                    list(results)
                }
            }
            .background(SettingsStyle.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Radius.tile, style: .continuous).strokeBorder(.white.opacity(0.14)) }
            .shadow(color: .black.opacity(0.5), radius: 40, y: 18)
            .scaledFrame(maxWidth: 600)
            .padding(.horizontal, 30)
            .padding(.top, 84)
        }
        .onChange(of: query) { selection = 0 }
        .onAppear { isFocused = true }
    }

    private func list(_ results: [SettingsEntry]) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, entry in
                        row(entry, isSelected: index == selection)
                            .onHover { if $0 { selection = index } }
                    }
                }
                .padding(8)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: min(CGFloat(results.count) * 54 + 14, 360) * scale)
            .onChange(of: selection) { if results.indices.contains(selection) { reader.scrollTo(results[selection].id) } }
        }
    }

    private func row(_ entry: SettingsEntry, isSelected: Bool) -> some View {
        Button { choose(entry) } label: {
            HStack(spacing: 13) {
                PageBadge(icon: entry.page.icon)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.title).scaledFont(TextSize.title, weight: .medium)
                    Text(entry.page.label).scaledFont(TextSize.body).foregroundStyle(NotchTheme.secondary)
                }
                Spacer()
            }
            .scaledPadding(.horizontal, 10).scaledFrame(height: 52)
            .background(RoundedRectangle(cornerRadius: Radius.block).fill(.white.opacity(isSelected ? 0.09 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func move(_ step: Int, _ count: Int) -> KeyPress.Result {
        selection = min(max(selection + step, 0), max(0, count - 1))
        return .handled
    }

    private func choose(_ entry: SettingsEntry) { onOpen(entry.page, entry) }
}
