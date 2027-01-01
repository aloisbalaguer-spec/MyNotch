//
//  NoticeViews.swift
//  MyNotch
//
//  Encoche fermée sans verre : l'annonce prolonge l'encoche, en noir (en verre : NoticeDrop).
//  Encoche ouverte : une bulle de verre.
//  Rien ne se trouve jamais derrière l'encoche physique, sur la première ligne.
//

import Defaults
import SwiftUI

// MARK: - Encoche fermée

struct ClosedNoticeView: View {
    let notice: NotchNotice
    let notchWidth: CGFloat
    let height: CGFloat

    @ObservedObject private var music = MusicManager.shared
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        switch notice.content {
        case .line(let icon, let tint, let title, let detail):
            NoticeLine(side: 118, notchWidth: notchWidth, height: height) {
                Image(systemName: icon).foregroundStyle(tint ?? notchAccent.color)
                Text(verbatim: title).lineLimit(1)
            } trailing: {
                NoticeDetail(detail: detail)
            }
        case .track:
            NoticeLine(side: 150, notchWidth: notchWidth, height: height) {
                NoticeArtwork(size: 24)
                Text(verbatim: music.songTitle).lineLimit(1)
            } trailing: {
                Text(verbatim: music.artistName).fontWeight(.medium)
                    .foregroundStyle(NotchTheme.secondary).lineLimit(1)
                NotchVisualizer()
            }
        case .event(let event):
            NoticeCard(width: 450, notchHeight: height, bodyHeight: 75) { EventNoticeBody(event: event) }
        case .timerEnd(let end):
            NoticeCard(width: 430, notchHeight: height, bodyHeight: 62) { TimerEndBody(end: end) }
        case .update(let update):
            NoticeCard(width: 450, notchHeight: height, bodyHeight: 62) { UpdateNoticeBody(notice: update) }
        }
    }
}

/// Deux côtés égaux autour de l'encoche physique.
struct NoticeLine<Leading: View, Trailing: View>: View {
    let side: CGFloat
    let notchWidth: CGFloat
    let height: CGFloat
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) { leading() }.frame(width: side, alignment: .leading)
            Color.clear.frame(width: notchWidth)
            HStack(spacing: 8) { trailing() }.frame(width: side, alignment: .trailing)
        }
        .font(.system(size: TextSize.body, weight: .semibold).monospacedDigit())
        .foregroundStyle(NotchTheme.text)
        .frame(height: height)
        .accessibilityElement(children: .combine)
    }
}

/// L'encoche descend : tout le contenu est sous la première ligne.
private struct NoticeCard<Content: View>: View {
    let width: CGFloat
    let notchHeight: CGFloat
    let bodyHeight: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 13) { content() }
            .padding(.horizontal, 8).padding(.bottom, 9)
            .frame(width: width - 2 * cornerRadiusInsets.closed.bottom, height: bodyHeight)
            .padding(.top, notchHeight)
            .foregroundStyle(NotchTheme.text)
    }
}

private struct NoticeTexts: View {
    let title: Text
    let detail: Text
    @Environment(\.noticeDetailColor) private var detailColor

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            title.font(.system(size: TextSize.title, weight: .bold)).lineLimit(1)
            detail.font(.system(size: TextSize.body).monospacedDigit()).foregroundStyle(detailColor).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

struct EventNoticeBody: View {
    let event: EventModel

    var body: some View {
        Capsule().fill(Color(event.calendar.color).opacity(NoticeStyle.solidOnGlass)).frame(width: 4.5, height: 42)
        TimelineView(.periodic(from: .now, by: 15)) { _ in
            NoticeTexts(
                title: Text(verbatim: event.title),
                detail: Text(verbatim: [event.startsIn(), event.placeName].compactMap { $0 }.joined(separator: " · ")))
        }
        Spacer(minLength: 0)
        EventNoticeButtons(event: event)
    }
}

private struct EventNoticeButtons: View {
    let event: EventModel

    var body: some View {
        HStack(spacing: 7) {
            NoticeButton(title: "Later") { EventAnnouncer.shared.snooze(event) }
            if let action = event.action {
                NoticeButton(title: action.title, isProminent: true) {
                    NSWorkspace.shared.open(action.url)
                    NoticeCenter.shared.dismiss()
                }
            }
        }
        .fixedSize()
    }
}

struct TimerEndBody: View {
    let end: NotchNotice.TimerEnd
    @Default(.moduleAccents) private var moduleAccents
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        ZStack {
            Circle().fill(NotchViews.timer.accent.opacity(0.18))
            Image(systemName: end.icon).font(.system(size: TextSize.title, weight: .bold))
                .foregroundStyle(NotchViews.timer.accent)
        }
        .frame(width: 36, height: 36)
        NoticeTexts(title: Text(end.title), detail: Text(end.detail))
        Spacer(minLength: 0)
        HStack(spacing: 7) { TimerEndButtons(end: end) }.fixedSize()
    }
}

private struct TimerEndButtons: View {
    let end: NotchNotice.TimerEnd
    private let clock = NotchClock.shared

    var body: some View {
        switch end {
        case .timer:
            NoticeButton(title: "+5 min") { act { clock.startTimer(minutes: 5) } }
            NoticeButton(title: "Stop", isProminent: true) { act {} }
        case .pomodoro:
            NoticeButton(title: "Extend") { act { clock.extendPomodoro(minutes: 5) } }
            NoticeButton(title: "Start", isProminent: true) {
                act { if !clock.pomodoro.countdown.isRunning { clock.togglePomodoro() } }
            }
        }
    }

    private func act(_ action: () -> Void) {
        action()
        NoticeCenter.shared.dismiss()
    }
}

extension NotchNotice.TimerEnd {
    var icon: String {
        switch self {
        case .timer: return "timer"
        case .pomodoro(let isBreak, _): return isBreak ? "cup.and.saucer.fill" : "brain.head.profile"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .timer: return "Timer finished"
        case .pomodoro(let isBreak, _): return isBreak ? "Time for a break" : "Back to work"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .timer(let minutes), .pomodoro(_, let minutes): return "\(minutes) min"
        }
    }
}

struct NoticeButton: View {
    let title: LocalizedStringKey
    var isProminent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: TextSize.body, weight: .semibold))
                .foregroundStyle(isProminent ? NotchTheme.onAccent : NotchTheme.text)
                .padding(.horizontal, 13).frame(height: 30)
                .background(Capsule().fill(.white.opacity(isProminent ? 0.96 : 0.14)))
                .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
    }
}

private struct NoticeDetail: View {
    let detail: NotchNotice.Detail
    @Environment(\.noticeDetailColor) private var detailColor

    var body: some View {
        switch detail {
        case .text(let text): Text(verbatim: text).foregroundStyle(detailColor).lineLimit(1)
        case .battery(let level, let isCharging):
            BatteryGlyph(level: level, isCharging: isCharging, isLowPower: false, height: 16)
        }
    }
}

private struct NoticeArtwork: View {
    let size: CGFloat
    @ObservedObject private var music = MusicManager.shared

    var body: some View {
        Image(nsImage: music.albumArt).resizable().aspectRatio(contentMode: .fill)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Volume et luminosité

/// Le niveau changé au clavier, sur la ligne de l'encoche.
struct ClosedLevelView: View {
    let type: SneakContentType
    let value: CGFloat
    let notchWidth: CGFloat
    let height: CGFloat
    @Default(.showClosedNotchHUDPercentage) private var showPercentage

    var body: some View {
        NoticeLine(side: 128, notchWidth: notchWidth, height: height) {
            Image(systemName: type.levelIcon(value)).contentTransition(.symbolEffect).frame(width: 20)
            Text(type.levelName).lineLimit(1).minimumScaleFactor(0.8)
        } trailing: {
            LevelBar(value: value).frame(width: showPercentage ? 78 : 104)
            if showPercentage { Text(verbatim: "\(Int((value * 100).rounded()))").frame(width: 24, alignment: .trailing) }
        }
    }
}

struct LevelBar: View {
    let value: CGFloat

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.white.opacity(0.2))
                .overlay(alignment: .leading) {
                    Capsule().fill(.white.opacity(NoticeStyle.solidOnGlass))
                        .frame(width: geo.size.width * min(max(value, 0), 1))
                }
                .clipShape(Capsule())
        }
        .frame(height: 6)
        .animation(.smooth(duration: 0.2), value: value)
    }
}

extension SneakContentType {
    var isLevel: Bool { [.volume, .brightness, .backlight, .mic].contains(self) }

    var levelName: LocalizedStringKey {
        switch self {
        case .volume: return "Volume"
        case .backlight: return "Keyboard"
        case .mic: return "Microphone"
        default: return "Brightness"
        }
    }

    func levelIcon(_ value: CGFloat) -> String {
        switch self {
        case .volume:
            if value <= 0 { return "speaker.slash.fill" }
            return value < 0.34 ? "speaker.wave.1.fill" : value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case .backlight: return "light.max"
        case .mic: return value > 0 ? "mic.fill" : "mic.slash.fill"
        default: return value < 0.5 ? "sun.min.fill" : "sun.max.fill"
        }
    }
}

// MARK: - Encoche ouverte

/// Une bulle de verre, à côté de la barre d'onglets.
struct NoticeBubble: View {
    static let gap: CGFloat = 10
    static let maximumWidth: CGFloat = 330

    let notice: NotchNotice

    @ObservedObject private var music = MusicManager.shared
    @Default(.notchAccent) private var notchAccent

    var body: some View {
        GlassBubble {
            switch notice.content {
            case .line(let icon, let tint, let title, let detail):
                Image(systemName: icon).foregroundStyle(tint ?? .white)
                Text(verbatim: title).lineLimit(1)
                NoticeDetail(detail: detail)
            case .track:
                NoticeArtwork(size: 28)
                Text(verbatim: music.songTitle).lineLimit(1)
                Text(verbatim: music.artistName).fontWeight(.medium).opacity(0.7).lineLimit(1)
            case .event(let event):
                Capsule().fill(Color(event.calendar.color).opacity(NoticeStyle.solidOnGlass)).frame(width: 4, height: 20)
                Text(verbatim: event.title).lineLimit(1)
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    Text(verbatim: event.startsIn()).opacity(0.7).fixedSize()
                }
                if let action = event.action {
                    NoticeButton(title: action.title) {
                        NSWorkspace.shared.open(action.url)
                        NoticeCenter.shared.dismiss()
                    }
                    .fixedSize()
                }
            case .timerEnd(let end):
                Image(systemName: end.icon)
                Text(end.title).lineLimit(1)
                TimerEndButtons(end: end).fixedSize()
            case .update(let update):
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28)
                update.title.lineLimit(1)
                if update == .ready, let progress = SoftwareUpdate.shared.shownProgress {
                    LevelBar(value: progress).frame(width: 90)
                } else {
                    UpdateNoticeButton(notice: update).fixedSize()
                }
            }
        }
    }
}

struct LevelBubble: View {
    let type: SneakContentType
    let value: CGFloat
    @Default private var showPercentage: Bool

    init(type: SneakContentType, value: CGFloat, percentage: Defaults.Key<Bool> = .showOpenNotchHUDPercentage) {
        self.type = type
        self.value = value
        _showPercentage = Default(percentage)
    }

    var body: some View {
        GlassBubble {
            Image(systemName: type.levelIcon(value)).contentTransition(.symbolEffect).frame(width: 20)
            LevelBar(value: value).frame(width: 120)
            if showPercentage { Text(verbatim: "\(Int((value * 100).rounded()))").frame(width: 26, alignment: .trailing) }
        }
    }
}

private struct GlassBubble<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 9) { content() }
            .font(.system(size: TextSize.body, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .frame(maxWidth: NoticeBubble.maximumWidth)
            .frame(height: GlassTabBar.height)
            .fixedSize(horizontal: true, vertical: false)
            .modifier(RestingGlass(shape: Capsule()))
            .environment(\.colorScheme, .dark)
            .environment(\.noticeDetailColor, NoticeStyle.detailOnGlass)
            .accessibilityElement(children: .contain)
    }
}
