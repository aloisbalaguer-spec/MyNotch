//
//  NotchHomeView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-18.
//  Modified by Harsh Vardhan Goswami & Richard Kunkli & Mustafa Ramadan
//  Refait pour MyNotch : trois présentations, lecture centrée sur la barre de temps.
//

import Defaults
import SwiftUI

// MARK: - Panneau Musique

struct MusicPane: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.musicLayout) private var layout
    @Environment(\.notchScale) private var scale
    @Environment(\.isNotchPreview) private var isPreview

    var body: some View {
        if musicManager.hasTrack || isPreview {
            switch layout {
            case .classic: classic
            case .upNext: upNext
            case .centered: centered
            }
        } else {
            NotchEmptyPane(icon: "music.note", message: "Nothing playing")
        }
    }

    private var classic: some View {
        HStack(spacing: 18 * scale) {
            AlbumArtView(size: 128 * scale, cornerRadius: 18 * scale)
            player(spacing: 9 * scale)
        }
        .frame(maxHeight: .infinity)
    }

    private var upNext: some View {
        HStack(spacing: 16 * scale) {
            AlbumArtView(size: 100 * scale, cornerRadius: 16 * scale)
            player(spacing: 7 * scale)
            NextEventTile().frame(width: 178 * scale, height: 134 * scale)
        }
        .frame(maxHeight: .infinity)
    }

    private func player(spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            TrackInfo()
            PlaybackBar()
            MusicControls()
        }
    }

    private var centered: some View {
        VStack(spacing: 7 * scale) {
            HStack(spacing: 12 * scale) {
                AlbumArtView(size: 46 * scale, cornerRadius: 12 * scale)
                TrackInfo(isCompact: true)
                NotchVisualizer()
            }
            Group {
                PlaybackBar()
                MusicControls()
            }
            .padding(.horizontal, 68 * scale)
        }
        .frame(maxHeight: .infinity)
    }
}

extension MusicManager {
    private static let placeholderTitle = PlaybackState(bundleIdentifier: "").title

    /// Faux au lancement : le lecteur contient alors un titre d'exemple.
    var hasTrack: Bool {
        !songTitle.isEmpty && songTitle != Self.placeholderTitle
    }
}

private struct AlbumArtView: View {
    let size: CGFloat
    let cornerRadius: CGFloat

    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.lightingEffect) private var lightingEffect

    var body: some View {
        Button(action: musicManager.openMusicApp) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(NotchPressStyle())
        .background { if lightingEffect { glow } }
        .accessibilityLabel(Text("Open music app"))
        .help(Text("Open music app"))
    }

    private var glow: some View {
        Image(nsImage: musicManager.albumArt)
            .resizable()
            .frame(width: size, height: size)
            .scaleEffect(1.3)
            .blur(radius: 40)
            .opacity(musicManager.isPlaying ? 0.5 : 0)
            .allowsHitTesting(false)
    }
}

private struct TrackInfo: View {
    var isCompact = false

    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.showAlbumName) private var showAlbumName
    @Default(.enableLyrics) private var enableLyrics
    @Environment(\.notchScale) private var scale
    @Environment(\.isNotchPreview) private var isPreview

    private var isSample: Bool { isPreview && !musicManager.hasTrack }

    private var title: String {
        isSample ? String(localized: "Track title") : musicManager.songTitle
    }

    private var subtitle: String {
        let artist = isSample ? String(localized: "Artist") : musicManager.artistName
        let album = isSample ? String(localized: "Album") : musicManager.album
        let parts = [artist, showAlbumName ? album : ""]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isCompact {
                Text(title).font(titleFont).lineLimit(1)
            } else {
                GeometryReader { geo in
                    MarqueeText(
                        .constant(title), font: titleFont, nsFont: .title3,
                        textColor: NotchTheme.text, frameWidth: geo.size.width)
                }
                .frame(height: 19 * scale)
            }
            Text(subtitle)
                .font(.system(size: 14 * scale))
                .foregroundStyle(NotchTheme.secondary)
                .lineLimit(1)
            if enableLyrics { LyricLine() }
        }
    }

    private var titleFont: Font { .system(size: 15 * scale, weight: .semibold) }
}

private struct LyricLine: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !musicManager.isPlaying)) { context in
            Text(line(at: context.date))
                .font(.system(size: 12 * scale))
                .foregroundStyle(accent)
                .lineLimit(1)
        }
    }

    private func line(at date: Date) -> String {
        if musicManager.isFetchingLyrics { return String(localized: "Loading lyrics…") }
        if !musicManager.syncedLyrics.isEmpty {
            return musicManager.lyricLine(at: musicManager.estimatedPlaybackPosition(at: date))
        }
        let plain = musicManager.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty
            ? String(localized: "No lyrics found") : plain.replacingOccurrences(of: "\n", with: " ")
    }
}

// MARK: - Barre de temps

private struct PlaybackBar: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.showTrackTime) private var showTrackTime
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    @State private var isDragging = false
    @State private var draggedValue: Double = 0
    @State private var lastDragged: Date = .distantPast

    /// Même largeur des deux côtés : la barre reste centrée sous le bouton lecture.
    private var timeWidth: CGFloat { (musicManager.songDuration >= 3600 ? 48 : 34) * scale }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !musicManager.isPlaying)) { context in
            let position = position(at: context.date)
            HStack(spacing: 8 * scale) {
                if showTrackTime { time(position).frame(width: timeWidth, alignment: .leading) }
                CustomSlider(
                    value: Binding(get: { position }, set: { draggedValue = $0 }),
                    range: 0...max(musicManager.songDuration, 0),
                    color: accent,
                    dragging: $isDragging,
                    lastDragged: $lastDragged,
                    onValueChange: { _ in MusicManager.shared.seek(to: draggedValue) }
                )
                .frame(height: 10)
                if showTrackTime {
                    time(musicManager.songDuration).frame(width: timeWidth, alignment: .trailing)
                }
            }
        }
    }

    /// Après un déplacement, garde la position choisie jusqu'à la réponse du lecteur (3 s au plus).
    private func position(at date: Date) -> Double {
        let isWaiting = musicManager.timestampDate.timeIntervalSince(lastDragged) <= -1
            && date.timeIntervalSince(lastDragged) < 3
        return isDragging || isWaiting
            ? draggedValue : musicManager.estimatedPlaybackPosition(at: date)
    }

    private func time(_ seconds: Double) -> some View {
        Text(Duration.seconds(seconds.isFinite ? seconds.rounded(.down) : 0).formatted(
            .time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond)))
            .font(.system(size: 11.5 * scale).monospacedDigit())
            .foregroundStyle(NotchTheme.secondary)
            .fixedSize()
    }
}

// MARK: - Commandes

/// Le bouton lecture est toujours au centre exact : les deux côtés ont la même largeur,
/// quel que soit leur nombre de boutons.
struct MusicControls: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.musicControlSlots) private var slots
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    var body: some View {
        let sides = Self.sides(of: slots)
        HStack(spacing: 4) {
            HStack(spacing: 4) { buttons(sides.left) }
                .frame(maxWidth: .infinity, alignment: .trailing)
            playButton
            HStack(spacing: 4) { buttons(sides.right) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func sides(
        of slots: [MusicControlButton]
    ) -> (left: [MusicControlButton], right: [MusicControlButton]) {
        let used = Array(slots.prefix(MusicControlButton.maxSlotCount))
        let hasPlay = used.contains(.playPause)
        let center = used.firstIndex(of: .playPause) ?? used.count / 2
        return (
            used[..<center].filter { $0 != .none },
            used[(center + (hasPlay ? 1 : 0))...].filter { $0 != .none && $0 != .playPause }
        )
    }

    private var playButton: some View {
        Button(action: musicManager.togglePlay) {
            Image(systemName: musicManager.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 14 * scale, weight: .semibold))
                .foregroundStyle(NotchTheme.onAccent)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 32 * scale, height: 32 * scale)
                .background(Circle().fill(accent))
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityLabel(Text("Play/Pause"))
    }

    private func buttons(_ side: [MusicControlButton]) -> some View {
        ForEach(Array(side.enumerated()), id: \.offset) { _, slot in button(slot) }
    }

    @ViewBuilder
    private func button(_ slot: MusicControlButton) -> some View {
        switch slot {
        case .shuffle:
            icon("shuffle", "Shuffle", isActive: musicManager.isShuffled, musicManager.toggleShuffle)
        case .previous:
            icon("backward.fill", "Previous", musicManager.previousTrack)
        case .next:
            icon("forward.fill", "Next", musicManager.nextTrack)
        case .repeatMode:
            icon(
                musicManager.repeatMode == .one ? "repeat.1" : "repeat", "Repeat",
                isActive: musicManager.repeatMode != .off, musicManager.toggleRepeat)
        case .favorite:
            icon(
                musicManager.isFavoriteTrack ? "heart.fill" : "heart", "Favorite",
                isActive: musicManager.isFavoriteTrack, musicManager.toggleFavoriteTrack
            )
            .disabled(!musicManager.canFavoriteTrack)
            .opacity(musicManager.canFavoriteTrack ? 1 : 0.35)
        case .goBackward:
            icon("gobackward.15", "Backward 15s") { musicManager.skip(seconds: -15) }
        case .goForward:
            icon("goforward.15", "Forward 15s") { musicManager.skip(seconds: 15) }
        case .volume:
            VolumeControlView()
        case .playPause, .none:
            EmptyView()
        }
    }

    private func icon(
        _ name: String, _ label: LocalizedStringKey, isActive: Bool = false,
        _ action: @escaping () -> Void
    ) -> some View {
        NotchIconButton(
            icon: name, label: label, isActive: isActive, diameter: 32 * scale,
            iconSize: 13 * scale, action: action)
    }
}

// MARK: - Ensuite

private struct NextEventTile: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    private let weather = WeatherManager.shared
    @Default(.showWeather) private var showWeather
    @State private var event: EventModel?
    @Environment(\.notchScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Up next")
                .font(.system(size: 12 * scale, weight: .semibold))
                .foregroundStyle(NotchTheme.secondary)
            if let event {
                EventRow(event: event)
            } else {
                Text("Nothing planned")
                    .font(.system(size: 13 * scale)).foregroundStyle(NotchTheme.secondary)
            }
            Spacer(minLength: 0)
            if showWeather, weather.report != nil { WeatherSlot() }
        }
        .padding(.vertical, 11 * scale)
        .padding(.horizontal, 13 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16).fill(NotchTheme.tile))
        .task { event = await calendarManager.nextEventToday() }
    }
}

// MARK: - Volume Control View

struct VolumeControlView: View {
    @ObservedObject var musicManager = MusicManager.shared
    @State private var volumeSliderValue: Double = 0.5
    @State private var dragging: Bool = false
    @State private var showVolumeSlider: Bool = false
    @State private var lastVolumeUpdateTime: Date = Date.distantPast
    private let volumeUpdateThrottle: TimeInterval = 0.1
    
    var body: some View {
        HStack(spacing: 4) {
            Button(action: {
                if musicManager.volumeControlSupported {
                    withAnimation(.easeInOut(duration: 0.12)) {
                        showVolumeSlider.toggle()
                    }
                }
            }) {
                Image(systemName: volumeIcon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(musicManager.volumeControlSupported ? .white : .gray)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(!musicManager.volumeControlSupported)
            .frame(width: 24)

            if showVolumeSlider && musicManager.volumeControlSupported {
                CustomSlider(
                    value: $volumeSliderValue,
                    range: 0.0...1.0,
                    color: .white,
                    dragging: $dragging,
                    lastDragged: .constant(Date.distantPast),
                    onValueChange: { newValue in
                        MusicManager.shared.setVolume(to: newValue)
                    },
                    onDragChange: { newValue in
                        let now = Date()
                        if now.timeIntervalSince(lastVolumeUpdateTime) > volumeUpdateThrottle {
                            MusicManager.shared.setVolume(to: newValue)
                            lastVolumeUpdateTime = now
                        }
                    }
                )
                .frame(width: 48, height: 8)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .clipped()
        .onReceive(musicManager.$volume) { volume in
            if !dragging {
                volumeSliderValue = volume
            }
        }
        .onReceive(musicManager.$volumeControlSupported) { supported in
            if !supported {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showVolumeSlider = false
                }
            }
        }
        .onChange(of: showVolumeSlider) { _, isShowing in
            if isShowing {
                // Sync volume from app when slider appears
                Task {
                    await MusicManager.shared.syncVolumeFromActiveApp()
                }
            }
        }
        .onDisappear {
            // volumeUpdateTask?.cancel() // No longer needed
        }
    }
    
    
    private var volumeIcon: String {
        if !musicManager.volumeControlSupported {
            return "speaker.slash"
        } else if volumeSliderValue == 0 {
            return "speaker.slash.fill"
        } else if volumeSliderValue < 0.33 {
            return "speaker.1.fill"
        } else if volumeSliderValue < 0.66 {
            return "speaker.2.fill"
        } else {
            return "speaker.3.fill"
        }
    }
}

struct CustomSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var color: Color = .white
    @Binding var dragging: Bool
    @Binding var lastDragged: Date
    var onValueChange: ((Double) -> Void)?
    var onDragChange: ((Double) -> Void)?

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = CGFloat(dragging ? 9 : 5)
            let rangeSpan = range.upperBound - range.lowerBound

            let progress = rangeSpan == .zero ? 0 : (value - range.lowerBound) / rangeSpan
            let filledTrackWidth = min(max(progress, 0), 1) * width

            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(.gray.opacity(0.3))
                    .frame(height: height)

                Rectangle()
                    .fill(color)
                    .frame(width: filledTrackWidth, height: height)
            }
            .cornerRadius(height / 2)
            .frame(height: 10)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        withAnimation {
                            dragging = true
                        }
                        let newValue = range.lowerBound + Double(gesture.location.x / width) * rangeSpan
                        value = min(max(newValue, range.lowerBound), range.upperBound)
                        onDragChange?(value)
                    }
                    .onEnded { _ in
                        onValueChange?(value)
                        dragging = false
                        lastDragged = Date()
                    }
            )
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: dragging)
        }
    }
}
