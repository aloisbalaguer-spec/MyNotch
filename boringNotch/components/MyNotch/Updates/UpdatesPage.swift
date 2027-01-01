//
//  UpdatesPage.swift
//  MyNotch
//
//  La page des mises à jour : l'icône, un anneau qui se remplit, un bouton.
//

import SwiftUI

enum UpdateStyle {
    static let color = NotchAccent.glacier.color
}

struct UpdatesPage: View {
    private let update = SoftwareUpdate.shared

    var body: some View {
        UpdateHero()
        SettingsCard {
            SettingsRow(
                "Install new versions",
                detail: update.choice == .night ? "Between 1 and 6 in the morning, when your Mac is idle" : nil,
                selection: Binding(get: { update.choice }, set: update.choose), label: \.label
            )
            .disabled(!update.checksAutomatically)
            .opacity(update.checksAutomatically ? 1 : 0.5)
            SettingsSwitch(
                title: "Automatically check for updates",
                isOn: Binding(get: { update.checksAutomatically }, set: update.setChecksAutomatically))
        }
        UpdateNotesCard()
    }
}

private struct UpdateHero: View {
    private let update = SoftwareUpdate.shared
    @Environment(SettingsMotion.self) private var motion: SettingsMotion?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                UpdateRing(phase: update.phase)
                Image(nsImage: NSApp.applicationIconImage).resizable().scaledFrame(width: 104, height: 104)
            }
            .scaledFrame(width: 148, height: 148)
            .accessibilityHidden(true)
            VStack(spacing: 4) {
                title.scaledFont(26, weight: .bold)
                detail.scaledFont(TextSize.title).foregroundStyle(NotchTheme.secondary)
                    .multilineTextAlignment(.center).monospacedDigit()
            }
            .scaledPadding(.top, 18).scaledPadding(.bottom, 20)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            buttons
        }
        .frame(maxWidth: .infinity)
        .scaledPadding(.top, 26).scaledPadding(.bottom, 34)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: update.phase)
    }

    private var title: Text {
        switch update.phase {
        case .idle: Text(verbatim: "MyNotch \(SoftwareUpdate.currentVersion)")
        case .checking: Text("Checking…")
        case .upToDate: Text("MyNotch is up to date")
        case .available: Text("MyNotch \(update.newVersion ?? "") is ready")
        case .installing: Text("Installing…")
        case .restarting: Text("Restarting…")
        case .failed: Text("The update did not work")
        }
    }

    private var detail: Text {
        switch update.phase {
        case .idle: Text("Check whether a new version exists")
        case .checking: Text("A few seconds")
        case .upToDate: Text("Version \(SoftwareUpdate.currentVersion)")
        case .available: Text("You have version \(SoftwareUpdate.currentVersion)")
        case .installing(let progress): Text(verbatim: progress.formatted(.percent.precision(.fractionLength(0))))
        case .restarting: Text("MyNotch will be right back")
        case .failed(let isOffline):
            isOffline ? Text("Check your connection, then try again") : Text("Try again later. Your version still works.")
        }
    }

    private var buttons: some View {
        HStack(spacing: 9) {
            if update.isAvailable {
                UpdateButton(title: "Install", isProminent: true, action: update.install).disabled(!update.canCheck)
            } else {
                UpdateButton(title: "Check", isProminent: true, action: update.check).disabled(!update.canCheck)
            }
            if !UpdateNote.current.isEmpty, !update.isAvailable, let motion {
                UpdateButton(title: motion.isExpanded ? "Hide what's new" : "See what's new") {
                    withAnimation(reduceMotion ? nil : .timingCurve(0.22, 0.8, 0.24, 1, duration: 0.42)) {
                        motion.isExpanded.toggle()
                    }
                }
            }
        }
        .opacity(update.isBusy ? 0.35 : 1)
    }
}

/// Vide au repos ; se remplit pendant l'installation ; tourne quand la durée est inconnue.
private struct UpdateRing: View {
    let phase: SoftwareUpdate.Phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settingsScale) private var scale

    private var progress: Double {
        switch phase {
        case .installing(let progress): progress
        case .restarting, .upToDate: 1
        case .checking: 0.22
        case .idle, .available, .failed: 0
        }
    }

    var body: some View {
        let stroke = StrokeStyle(lineWidth: 4 * scale, lineCap: .round)
        ZStack {
            Circle().stroke(.white.opacity(0.08), style: stroke)
            TimelineView(.animation(paused: phase != .checking || reduceMotion)) { context in
                let turn = phase == .checking && !reduceMotion
                    ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1 : 0
                Circle().trim(from: 0, to: progress)
                    .stroke(UpdateStyle.color, style: stroke)
                    .rotationEffect(.degrees(360 * turn - 90))
                    .animation(nil, value: turn)
            }
            .opacity(progress > 0 ? 1 : 0)
        }
        .padding(2 * scale)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: progress)
    }
}

private struct UpdateButton: View {
    let title: LocalizedStringKey
    var isProminent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).scaledFont(TextSize.title, weight: .semibold)
                .foregroundStyle(isProminent ? NotchTheme.onAccent : NotchTheme.text)
                .scaledPadding(.horizontal, 20).scaledFrame(height: 36)
                .background(Capsule().fill(isProminent ? NotchTheme.text : NotchTheme.tile))
                .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
    }
}

/// Les nouveautés de la version installée, à la demande.
private struct UpdateNotesCard: View {
    @Environment(SettingsMotion.self) private var motion: SettingsMotion?

    var body: some View {
        if motion?.isExpanded == true, !UpdateNote.current.isEmpty {
            SettingsCard {
                SettingsTitle("What's New")
                ForEach(UpdateNote.current) { note in
                    SettingsRow(title: "\(note.title)", detail: note.text.isEmpty ? nil : "\(note.text)") { EmptyView() }
                }
            }
            .transition(.opacity)
        }
    }
}

// MARK: - L'accueil des réglages

/// La tuile Général, élargie quand une version est prête.
struct UpdateTile: View {
    /// Largeur laissée à « Général ».
    let generalWidth: CGFloat
    let onOpen: (SettingsPage) -> Void
    private let update = SoftwareUpdate.shared

    var body: some View {
        HStack(spacing: 0) {
            // Derrière, la tuile entière ouvre Général.
            Color.clear.frame(width: generalWidth).allowsHitTesting(false)
            SettingsStyle.line.frame(width: 1).scaledPadding(.vertical, 22).allowsHitTesting(false)
            Button { onOpen(.updates) } label: {
                // En petite fenêtre, l'icône laisse la place au numéro.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Image(nsImage: NSApp.applicationIconImage).resizable().scaledFrame(width: 46, height: 46)
                            .accessibilityHidden(true)
                        version
                    }
                    version
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .scaledPadding(.leading, 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                update.install()
                onOpen(.updates)
            } label: {
                Text("Install").scaledFont(TextSize.body, weight: .semibold).foregroundStyle(NotchTheme.onAccent).fixedSize()
                    .scaledPadding(.horizontal, 12).scaledFrame(height: 30)
                    .background(Capsule().fill(NotchTheme.text)).contentShape(Capsule())
            }
            .buttonStyle(NotchPressStyle())
            .scaledPadding(.trailing, 14)
        }
    }

    private var version: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: update.newVersion ?? "").fontWeight(.semibold)
            Text("Ready").foregroundStyle(NotchTheme.secondary)
        }
        .scaledFont(TextSize.body).lineLimit(1).fixedSize()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - L'annonce

/// Encoche fermée : la version prête, puis son installation, sur la même bulle.
struct UpdateNoticeBody: View {
    let notice: NotchNotice.Update
    private let update = SoftwareUpdate.shared

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 42, height: 42).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            notice.title.font(.system(size: TextSize.title, weight: .bold)).lineLimit(1)
            if notice == .ready, let progress = update.shownProgress {
                LevelBar(value: progress).frame(height: 15)
            } else {
                notice.detail.font(.system(size: TextSize.body)).opacity(0.82).lineLimit(1)
            }
        }
        if update.shownProgress == nil || notice == .installed {
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                if notice == .ready, !update.hasFailed {
                    NoticeButton(title: "Later") { NoticeCenter.shared.dismiss() }
                }
                UpdateNoticeButton(notice: notice)
            }
            .fixedSize()
        }
    }
}

struct UpdateNoticeButton: View {
    let notice: NotchNotice.Update
    private let update = SoftwareUpdate.shared

    var body: some View {
        if notice == .ready, !update.hasFailed {
            NoticeButton(title: "Install", isProminent: true, action: update.installFromNotice)
        } else {
            NoticeButton(title: notice == .ready ? "See" : "What's New", isProminent: true) {
                NoticeCenter.shared.dismiss()
                SettingsWindowController.shared.showWindow(page: .updates, isExpanded: notice == .installed)
            }
        }
    }
}

extension SoftwareUpdate {
    /// Ce que montre la barre d'une annonce ; absent quand rien ne s'installe.
    var shownProgress: Double? {
        switch phase {
        case .installing(let progress): progress
        case .restarting: 1
        case .idle, .checking, .upToDate, .available, .failed: nil
        }
    }

    var hasFailed: Bool {
        if case .failed = phase { return true }
        return false
    }
}

@MainActor
extension NotchNotice.Update {
    var title: Text {
        switch self {
        case .ready: Text(verbatim: "MyNotch \(SoftwareUpdate.shared.newVersion ?? "")")
        case .installed: Text("MyNotch is up to date")
        }
    }

    var detail: Text {
        switch self {
        case .ready: SoftwareUpdate.shared.hasFailed ? Text("The update did not work") : Text("Ready to install")
        case .installed: Text("Version \(SoftwareUpdate.currentVersion)")
        }
    }
}
