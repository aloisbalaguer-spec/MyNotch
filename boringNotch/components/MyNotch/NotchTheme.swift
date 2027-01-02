//
//  NotchTheme.swift
//  MyNotch
//
//  Couleurs, courbes et réglages d'apparence de l'encoche.
//

import Defaults
import SwiftUI

enum NotchTheme {
    static let text = Color(rgb: 0xF5F5F7)
    static let secondary = Color(rgb: 0xA1A1AA)
    static let positive = Color(rgb: 0x5FD08A)
    static let negative = Color(rgb: 0xFF8A80)
    static let onAccent = Color(rgb: 0x0B0F14)
    static let tile = Color.white.opacity(0.07)
    static let track = Color.white.opacity(0.12)

    /// Ouverture et fermeture : douces, sans rebond.
    static let openAnimation = Animation.timingCurve(0.22, 0.8, 0.24, 1, duration: 0.42)
    /// Clic sur un onglet : même courbe que MyMoney.
    static let tabDuration = 0.45
    static let tabAnimation = Animation.timingCurve(0.22, 0.8, 0.24, 1, duration: tabDuration)
}

/// Les six tailles de texte et d'icône de MyNotch.
enum TextSize {
    static let caption: CGFloat = 11
    static let body: CGFloat = 13
    static let title: CGFloat = 15
    static let large: CGFloat = 20
    static let display: CGFloat = 30
    static let hero: CGFloat = 52
}

/// Arrondis emboîtés : un cadre dans un autre prend le cran du dessous.
enum Radius {
    static let tile: CGFloat = 22
    static let block: CGFloat = 14
    static let small: CGFloat = 8
    static let tiny: CGFloat = 4
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255)
    }
}

// MARK: - Choix proposés

enum NotchAccent: String, CaseIterable, Identifiable, Defaults.Serializable {
    case glacier, lavender, sage, graphite, amber, rose

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .glacier: return Color(rgb: 0x8DB8FF)
        case .lavender: return Color(rgb: 0xBCA4FF)
        case .sage: return Color(rgb: 0x93C9A0)
        case .graphite: return Color(rgb: 0xF5F5F7)
        case .amber: return Color(rgb: 0xE0BE80)
        case .rose: return Color(rgb: 0xF59AC8)
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .glacier: return "Glacier"
        case .lavender: return "Lavender"
        case .sage: return "Sage"
        case .graphite: return "Graphite"
        case .amber: return "Amber"
        case .rose: return "Rose"
        }
    }
}

enum TabBarStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    case icons, bottom

    var id: String { rawValue }

    /// Place prise sous l'encoche par la barre décrochée.
    var detachedHeight: CGFloat { self == .bottom ? GlassTabBar.gap + GlassTabBar.height : 0 }

    var label: LocalizedStringKey {
        switch self {
        case .icons: return "Icons"
        case .bottom: return "At the bottom"
        }
    }
}

enum PanelSize: String, CaseIterable, Identifiable, Defaults.Serializable {
    case compact, regular, large

    var id: String { rawValue }

    var width: CGFloat {
        switch self {
        case .compact: return 600
        case .regular: return 660
        case .large: return 740
        }
    }

    /// Échelle du contenu.
    var scale: CGFloat {
        switch self {
        case .compact: return 0.9
        case .regular: return 1
        case .large: return 1.12
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .compact: return "Compact"
        case .regular: return "Normal"
        case .large: return "Large"
        }
    }
}

enum ClosedSlot: String, CaseIterable, Identifiable, Defaults.Serializable {
    case artwork, visualizer, timer, weather, battery, shelf, notes, mac, none

    var id: String { rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .artwork: return "Artwork"
        case .visualizer: return "Visualizer"
        case .timer: return "Timers"
        case .weather: return "Weather"
        case .battery: return "Battery"
        case .shelf: return "Shelf"
        case .notes: return "Notes"
        case .mac: return "Mac status"
        case .none: return "Nothing"
        }
    }
}

extension Defaults.Keys {
    static let notchAccent = Key<NotchAccent>("notchAccent", default: .glacier)
    /// Couleur propre à un module ; un module absent suit la couleur d'accent.
    static let moduleAccents = Key<[String: NotchAccent]>("moduleAccents", default: [:])
    static let tabBarStyle = Key<TabBarStyle>("tabBarStyle", default: .bottom)
    static let panelSize = Key<PanelSize>("panelSize", default: .regular)
    static let closedLeftSlot = Key<ClosedSlot>("closedLeftSlot", default: .artwork)
    static let closedRightSlot = Key<ClosedSlot>("closedRightSlot", default: .visualizer)
    /// Un minuteur en marche ou des fichiers en attente prennent la place des éléments choisis.
    static let closedNotchAdapts = Key<Bool>("closedNotchAdapts", default: true)
    static let swipeBetweenTabs = Key<Bool>("swipeBetweenTabs", default: true)
    static let showAlbumName = Key<Bool>("showAlbumName", default: true)
    static let showTrackTime = Key<Bool>("showTrackTime", default: true)
    static let moduleOrder = Key<[NotchViews]>("moduleOrder", default: NotchViews.allCases)
    static let showMusic = Key<Bool>("showMusic", default: true)
    static let showEventHours = Key<Bool>("showEventHours", default: true)
    static let showEventPlace = Key<Bool>("showEventPlace", default: true)
    static let showReminders = Key<Bool>("showReminders", default: true)
    static let profileButtonInNotch = Key<Bool>("profileButtonInNotch", default: true)
}

// MARK: - Modules

extension NotchViews: Defaults.Serializable {}

/// Les onglets affichés ; la vue se redessine dès qu'un de ces réglages change.
@propertyWrapper
struct EnabledModules: DynamicProperty {
    @Default(.moduleOrder) private var order
    @Default(.timeTools) private var tools
    @Default(.showMusic) private var music
    @Default(.showCalendar) private var calendar
    @Default(.showTimer) private var timer
    @Default(.showStopwatch) private var stopwatch
    @Default(.showWeather) private var weather
    @Default(.showBluetooth) private var bluetooth
    @Default(.boringShelf) private var shelf
    @Default(.showApps) private var apps
    @Default(.showNotes) private var notes
    @Default(.showClipboard) private var clipboard
    @Default(.showMac) private var mac
    @Default(.showFinance) private var finance

    var wrappedValue: [NotchViews] { NotchViews.enabled }
}

extension NotchViews {
    var label: LocalizedStringKey {
        switch self {
        case .music: return "Music"
        case .calendar: return "Calendar"
        case .timer: return "Timers"
        case .stopwatch: return "Stopwatch"
        case .weather: return "Weather"
        case .bluetooth: return "Bluetooth"
        case .shelf: return "Shelf"
        case .apps: return "Apps"
        case .notes: return "Notes"
        case .clipboard: return "Clipboard"
        case .mac: return "Mac status"
        case .finance: return "Finance"
        }
    }

    var icon: String {
        switch self {
        case .music: return "music.note"
        case .calendar: return "calendar"
        case .timer: return "timer"
        case .stopwatch: return "stopwatch"
        case .weather: return "cloud.sun.fill"
        case .bluetooth: return "airpodspro"
        case .shelf: return "tray.fill"
        case .apps: return "square.grid.2x2.fill"
        case .notes: return "square.and.pencil"
        case .clipboard: return "doc.on.clipboard.fill"
        case .mac: return "cpu"
        case .finance: return "creditcard.fill"
        }
    }

    var accent: Color {
        (Defaults[.moduleAccents][rawValue] ?? Defaults[.notchAccent]).color
    }

    /// L'ordre choisi, complété par les modules ajoutés depuis son enregistrement.
    static func normalized(_ order: [NotchViews]) -> [NotchViews] {
        let known = order.reduce(into: [NotchViews]()) { if !$0.contains($1) { $0.append($1) } }
        return known + allCases.filter { !known.contains($0) }
    }

    /// Le réglage qui affiche ou masque ce module.
    var visibilityKey: Defaults.Key<Bool> {
        switch self {
        case .music: return .showMusic
        case .calendar: return .showCalendar
        case .timer: return .showTimer
        case .stopwatch: return .showStopwatch
        case .weather: return .showWeather
        case .bluetooth: return .showBluetooth
        case .shelf: return .boringShelf
        case .apps: return .showApps
        case .notes: return .showNotes
        case .clipboard: return .showClipboard
        case .mac: return .showMac
        case .finance: return .showFinance
        }
    }

    /// Les modules proposés : le chrono n'a son onglet que s'il est séparé du minuteur, et Finance que si MyMoney est là.
    static func available(order: [NotchViews], tools: TimeTools, hasMoney: Bool = MoneyApp.isInstalled) -> [NotchViews] {
        normalized(order).filter { ($0 != .stopwatch || tools == .separate) && ($0 != .finance || hasMoney) }
    }

    static var enabled: [NotchViews] {
        available(order: Defaults[.moduleOrder], tools: Defaults[.timeTools])
            .filter { Defaults[$0.visibilityKey] }
    }

    /// Onglet montré à l'ouverture : la musique si elle joue, puis un minuteur en marche, sinon le calendrier.
    static func contextual(
        enabled: [NotchViews], current: NotchViews, isPlaying: Bool,
        isTiming: Bool = false, isStopwatchOnly: Bool = false, prefersShelf: Bool, remembersLast: Bool
    ) -> NotchViews {
        let wanted: [NotchViews?] = [
            remembersLast ? current : nil,
            prefersShelf ? .shelf : nil,
            isPlaying ? .music : nil,
            isTiming && isStopwatchOnly ? .stopwatch : nil,
            isTiming ? .timer : nil,
            .calendar,
        ]
        return wanted.compactMap { $0 }.first(where: enabled.contains) ?? enabled.first ?? .music
    }
}

// MARK: - Valeurs transmises aux panneaux

private struct NotchAccentKey: EnvironmentKey {
    static let defaultValue = NotchAccent.glacier.color
}

private struct NotchPreviewKey: EnvironmentKey {
    static let defaultValue = false
}

private struct NotchScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    var notchAccent: Color {
        get { self[NotchAccentKey.self] }
        set { self[NotchAccentKey.self] = newValue }
    }

    /// Vrai dans l'aperçu des réglages : un exemple remplace les données absentes.
    var isNotchPreview: Bool {
        get { self[NotchPreviewKey.self] }
        set { self[NotchPreviewKey.self] = newValue }
    }

    var notchScale: CGFloat {
        get { self[NotchScaleKey.self] }
        set { self[NotchScaleKey.self] = newValue }
    }
}

// MARK: - Boutons

/// Bouton rond à icône : fond discret au survol, couleur d'accent quand il est actif.
struct NotchIconButton: View {
    let icon: String
    let label: LocalizedStringKey
    var isActive = false
    var diameter: CGFloat = 32
    var iconSize: CGFloat = TextSize.title
    var tint: Color = NotchTheme.text
    let action: () -> Void

    @Environment(\.notchAccent) private var accent
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .scaledFont(iconSize, weight: .medium)
                .foregroundStyle(isActive ? accent : tint)
                .contentTransition(.symbolEffect)
                .scaledFrame(width: diameter, height: diameter)
                .background(Circle().fill(isHovering ? NotchTheme.track : .clear))
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle())
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help(Text(label))
    }
}

struct NotchPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Capsule teintée, comme les boutons de MyMoney.
struct NotchCapsuleButton: View {
    let title: LocalizedStringKey
    var isProminent = false
    let action: () -> Void

    @Environment(\.notchAccent) private var accent

    var body: some View {
        Button(action: action) {
            Text(title)
                .scaledFont(TextSize.body, weight: .semibold)
                .foregroundStyle(isProminent ? NotchTheme.onAccent : accent)
                .scaledPadding(.horizontal, 12)
                .scaledPadding(.vertical, 6)
                .background(Capsule().fill(accent.opacity(isProminent ? 1 : 0.15)))
                .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
    }
}
