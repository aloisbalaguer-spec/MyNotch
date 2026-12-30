//
//  NotchWelcomeView.swift
//  MyNotch
//
//  Pages de la première ouverture.
//

import Defaults
import SwiftUI

struct NotchWelcomeView: View {
    /// Hauteur de la barre de menus, cachée en partie par l'encoche physique.
    let headerHeight: CGFloat

    private let welcome = Welcome.shared
    @State private var access = WelcomeAccess()
    @Default(.notchAccent) private var accent

    var body: some View {
        ZStack(alignment: .top) {
            WelcomePage(step: welcome.step, access: access)
                .id(welcome.step)
                .frame(height: welcome.step.size.height, alignment: .top)
                .padding(.top, headerHeight)
                .transition(.opacity.animation(.easeOut(duration: 0.24)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(NotchTheme.text)
        .environment(\.notchAccent, accent.color)
        .tint(accent.color)
        .task {
            // Un accès s'accorde aussi depuis les réglages de macOS : l'état affiché reste le vrai.
            while !Task.isCancelled {
                if welcome.step != .hello { await access.refresh() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

struct WelcomePage: View {
    let step: Welcome.Step
    let access: WelcomeAccess

    var body: some View {
        switch step {
        case .hello: WelcomeHello()
        case .music: WelcomeMusic()
        case .city: WelcomeCity()
        case .access: WelcomeAccessPage(access: access)
        case .gestures: WelcomeGestures()
        case .ready: WelcomeReady()
        }
    }
}

// MARK: - Bonjour

private struct WelcomeHello: View {
    static let duration = 4.0
    private static let tracing = duration * 0.88

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var showsDot = false

    var body: some View {
        Button { Welcome.shared.next() } label: {
            ZStack {
                BonjourShape()
                    .trim(from: 0, to: progress)
                    .stroke(style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                BonjourDot().scale(showsDot ? 1 : 0.01, anchor: .center).opacity(showsDot ? 1 : 0)
            }
            .frame(width: 236, height: 92)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) {
                Text("Click to skip").font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary)
                    .padding(.trailing, 20).padding(.bottom, 14)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "Bonjour"))
        .accessibilityHint(Text("Click to skip"))
        .task { await play() }
    }

    private func play() async {
        do {
            if reduceMotion {
                (progress, showsDot) = (1, true)
            } else {
                try await Task.sleep(for: .seconds(0.3))
                withAnimation(.timingCurve(0.45, 0.05, 0.4, 1, duration: Self.tracing)) { progress = 1 }
                try await Task.sleep(for: .seconds(Self.tracing))
                withAnimation(.easeOut(duration: 0.12)) { showsDot = true }
            }
            try await Task.sleep(for: .seconds(1.4))
            Welcome.shared.next()
        } catch {
            // Passé d'un clic : la page suivante est déjà là.
        }
    }
}

// MARK: - Gabarit

struct WelcomeLayout<Content: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var next: LocalizedStringKey = "Continue"
    var canContinue = true
    var other: (title: LocalizedStringKey, action: () -> Void)?
    @ViewBuilder let content: Content

    private let welcome = Welcome.shared
    @Environment(\.notchAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: TextSize.large, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(detail).font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary).padding(.top, 2)
            content.padding(.top, 13)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                dots
                Spacer()
                if welcome.canGoBack {
                    NotchCapsuleButton(title: "Back") { welcome.back() }.environment(\.notchAccent, NotchTheme.secondary)
                }
                if let other { NotchCapsuleButton(title: other.title, action: other.action) }
                NotchCapsuleButton(title: next, isProminent: true) { welcome.next() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canContinue)
                    .opacity(canContinue ? 1 : 0.4)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 6)
        .padding(.bottom, 18)
    }

    @ViewBuilder
    private var dots: some View {
        let steps = welcome.countedSteps
        if steps.count > 1 {
            HStack(spacing: 5) {
                ForEach(steps, id: \.self) { step in
                    Capsule().fill(step == welcome.step ? accent : NotchTheme.track)
                        .frame(width: step == welcome.step ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Step \((steps.firstIndex(of: welcome.step) ?? 0) + 1) of \(steps.count)"))
        }
    }
}

private extension View {
    func welcomeTile() -> some View {
        background(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).fill(NotchTheme.tile))
    }
}

// MARK: - Musique

private struct WelcomeMusic: View {
    @Bindable private var welcome = Welcome.shared
    @Environment(\.notchAccent) private var accent

    var body: some View {
        WelcomeLayout(
            title: "Where does your music play?", detail: "MyNotch shows and controls the current track."
        ) {
            HStack(spacing: 8) {
                ForEach(Welcome.sources) { card($0) }
            }
        }
    }

    private func card(_ source: MediaControllerType) -> some View {
        let isOn = welcome.source == source
        return Button { welcome.source = source } label: {
            VStack(alignment: .leading, spacing: 1) {
                Image(systemName: source.welcomeIcon).font(.system(size: TextSize.title, weight: .medium))
                    .foregroundStyle(isOn ? accent : NotchTheme.secondary).frame(height: 20).padding(.bottom, 7)
                Text(LocalizedStringKey(source.rawValue)).font(.system(size: TextSize.body, weight: .semibold))
                Text(source.welcomeDetail).font(.system(size: TextSize.caption)).foregroundStyle(NotchTheme.secondary)
            }
            .lineLimit(1)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).fill(isOn ? accent.opacity(0.12) : NotchTheme.tile))
            .overlay(RoundedRectangle(cornerRadius: Radius.block, style: .continuous).strokeBorder(accent, lineWidth: 1.5).opacity(isOn ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle())
        .animation(.easeOut(duration: 0.18), value: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension MediaControllerType {
    var welcomeIcon: String {
        switch self {
        case .nowPlaying: return "waveform"
        case .appleMusic: return "music.note"
        case .spotify, .youtubeMusic: return "play.fill"
        }
    }

    var welcomeDetail: LocalizedStringKey {
        switch self {
        case .nowPlaying: return "All apps"
        case .appleMusic: return "With favorites"
        case .spotify: return "The Spotify app"
        case .youtubeMusic: return "Unofficial app"
        }
    }
}

// MARK: - Météo

private struct WelcomeCity: View {
    private let weather = WeatherManager.shared
    @Default(.weatherPlace) private var place
    @Default(.weatherFollowsLocation) private var followsLocation
    @State private var search = CitySearch()
    @FocusState private var isSearching: Bool

    private var isChosen: Bool { place != nil || followsLocation }

    var body: some View {
        WelcomeLayout(
            title: "Weather from where?", detail: "Only an approximate position is sent, within about 1 km",
            canContinue: isChosen, other: isChosen ? nil : ("Later", { Welcome.shared.next() })
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundStyle(NotchTheme.secondary)
                        TextField("City name", text: $search.query)
                            .textFieldStyle(.plain).focused($isSearching)
                            .onSubmit { if let first = search.results.first { choose(first) } }
                    }
                    .font(.system(size: TextSize.body)).padding(.horizontal, 13).frame(height: 32)
                    .background(Capsule().fill(NotchTheme.tile))
                    SettingsChip(title: Text("My location"), icon: "location.fill", isOn: followsLocation) {
                        search.query = ""
                        Task { await weather.useCurrentLocation() }
                    }
                }
                ZStack(alignment: .topLeading) { Color.clear; answer }.frame(height: 62)
            }
        }
        .task(id: search.query) { await search.run() }
        .onAppear { isSearching = true }
    }

    @ViewBuilder
    private var answer: some View {
        if !search.results.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                ForEach(search.results, id: \.self) { result in
                    SettingsChip(title: Text(verbatim: result.name), icon: "mappin", isOn: false) { choose(result) }
                }
            }
        } else if let message = search.message {
            Text(message).font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.secondary)
        } else if followsLocation, weather.problem == .locationDenied {
            Text("Location not allowed. Choose a city instead.")
                .font(.system(size: TextSize.body)).foregroundStyle(NotchTheme.negative)
        } else if !followsLocation, let place {
            SettingsChip(title: Text(verbatim: place.name), icon: "checkmark", isOn: true) {}
        }
    }

    private func choose(_ result: WeatherPlace) {
        search.query = ""
        Task { await weather.choose(result) }
    }
}

// MARK: - Accès

private struct WelcomeAccessPage: View {
    let access: WelcomeAccess

    var body: some View {
        WelcomeLayout(
            title: "What MyNotch can use", detail: "Turn on only what you need. Everything can be changed later."
        ) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(WelcomeAccess.Item.allCases) { row($0) }
            }
        }
    }

    private func row(_ item: WelcomeAccess.Item) -> some View {
        HStack(spacing: 11) {
            Image(systemName: item.icon).font(.system(size: TextSize.title, weight: .medium)).foregroundStyle(.tint).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: TextSize.body, weight: .semibold))
                Text(access.waiting.contains(item) ? "Allow it in System Settings" : item.detail)
                    .font(.system(size: TextSize.caption)).foregroundStyle(NotchTheme.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 4)
            Toggle(item.title, isOn: Binding(
                get: { access.granted.contains(item) },
                set: { _ in Task { await access.toggle(item) } })
            )
            .labelsHidden().toggleStyle(WelcomeSwitchStyle())
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
        .welcomeTile()
    }
}

/// L'interrupteur de macOS devient gris dès que la fenêtre n'a pas le clavier : activé ou non, on ne
/// verrait plus la différence.
private struct WelcomeSwitchStyle: ToggleStyle {
    @Environment(\.notchAccent) private var accent

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule().fill(configuration.isOn ? accent : NotchTheme.track)
                .frame(width: 38, height: 22)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 18, height: 18).padding(2)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.18), value: configuration.isOn)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

// MARK: - Fin

private struct WelcomeReady: View {
    var body: some View {
        WelcomeLayout(
            title: "You're all set", detail: "Colors, tabs and profiles are chosen in the settings.", next: "Done",
            other: ("Open settings", {
                Welcome.shared.finish()
                SettingsWindowController.shared.showWindow()
            })
        ) { EmptyView() }
    }
}
