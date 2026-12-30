//
//  NotchHomeView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-18.
//  Modified by Harsh Vardhan Goswami & Richard Kunkli & Mustafa Ramadan
//  Refait pour MyNotch : lecteur et paroles, ou grande pochette.
//

import Defaults
import SwiftUI

// MARK: - Panneau Musique

/// Le lecteur à gauche, les paroles à droite ; sans paroles, une grande pochette.
struct MusicPane: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.enableLyrics) private var enableLyrics
    @Environment(\.notchScale) private var scale
    @Environment(\.isNotchPreview) private var isPreview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasLyrics: Bool {
        enableLyrics && musicManager.hasTrack
            && (!musicManager.syncedLyrics.isEmpty
                || !musicManager.currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        if musicManager.hasTrack || isPreview {
            Group {
                if hasLyrics { withLyrics } else { withArtwork }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .animation(reduceMotion ? nil : NotchTheme.openAnimation, value: hasLyrics)
        } else {
            NotchEmptyPane(
                icon: "music.note", title: "Nothing playing", message: "Start a song: its cover and buttons will come here.")
        }
    }

    private var withLyrics: some View {
        HStack(spacing: 26 * scale) {
            VStack(spacing: 12 * scale) {
                HStack(spacing: 12 * scale) {
                    AlbumArtView(size: 58 * scale, cornerRadius: Radius.block * scale)
                    TrackInfo()
                }
                PlaybackBar()
                MusicControls()
            }
            .frame(width: 292 * scale)
            LyricsView()
        }
    }

    private var withArtwork: some View {
        HStack(spacing: 24 * scale) {
            AlbumArtView(size: 156 * scale, cornerRadius: Radius.tile * scale)
            VStack(alignment: .leading, spacing: 13 * scale) {
                TrackInfo(isLarge: true)
                PlaybackBar()
                MusicControls()
            }
        }
    }
}

/// Les couleurs de la pochette, derrière tout l'onglet.
struct MusicBackdrop: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Environment(\.isNotchPreview) private var isPreview

    var body: some View {
        if musicManager.hasTrack || isPreview {
            GeometryReader { geo in
                Image(nsImage: musicManager.albumArt)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(1.25)
                    .blur(radius: 48, opaque: true)
                    .saturation(1.25)
                    .overlay(Color.black.opacity(0.52))
            }
            .id(musicManager.songTitle)
            .transition(.opacity.animation(.easeInOut(duration: 0.8)))
        }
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

    var body: some View {
        Button(action: musicManager.openMusicApp) {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityLabel(Text("Open music app"))
        .help(Text("Open music app"))
    }
}

private struct TrackInfo: View {
    var isLarge = false

    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.showAlbumName) private var showAlbumName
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
            GeometryReader { geo in
                MarqueeText(
                    .constant(title), font: titleFont, nsFont: isLarge ? .title1 : .title3,
                    textColor: NotchTheme.text, frameWidth: geo.size.width)
            }
            .frame(height: (isLarge ? 28 : 20) * scale)
            Text(subtitle)
                .font(.system(size: (isLarge ? 14.5 : 12.5) * scale))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
        }
    }

    private var titleFont: Font { .system(size: (isLarge ? 22 : 16) * scale, weight: .bold) }
}

/// La ligne chantée en grand, ses voisines autour ; elles glissent à chaque vers.
private struct LyricsView: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @EnvironmentObject private var vm: BoringViewModel
    @Environment(\.notchScale) private var scale

    var body: some View {
        if musicManager.syncedLyrics.isEmpty {
            ScrollView(.vertical) {
                Text(musicManager.currentLyrics)
                    .font(.system(size: TextSize.title * scale, weight: .semibold)).lineSpacing(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 14)
            }
            .scrollIndicators(.never)
            .mask(fade)
            .onHover { vm.isHoveringCalendar = $0 }
            .onDisappear { vm.isHoveringCalendar = false }
        } else {
            TimelineView(.animation(minimumInterval: 0.2, paused: !musicManager.isPlaying)) { context in
                SyncedLyrics(
                    lines: musicManager.syncedLyrics.map(\.text),
                    current: LyricsTiming.index(
                        at: musicManager.estimatedPlaybackPosition(at: context.date),
                        in: musicManager.syncedLyrics.map(\.time)))
            }
        }
    }

    private var fade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                .init(color: .black, location: 0.88), .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
    }
}

enum LyricsTiming {
    /// La dernière ligne commencée ; -1 avant la première.
    static func index(at position: Double, in times: [Double]) -> Int {
        (times.firstIndex { $0 > position } ?? times.count) - 1
    }
}

private struct SyncedLyrics: View, Equatable {
    let lines: [String]
    let current: Int
    @Environment(\.notchScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func == (a: Self, b: Self) -> Bool { a.current == b.current && a.lines == b.lines }

    var body: some View {
        let shown = (current - 1...current + 2).filter(lines.indices.contains)
        VStack(alignment: .leading, spacing: 9 * scale) {
            ForEach(shown, id: \.self) { index in
                Text(lines[index].isEmpty ? "♪" : lines[index])
                    .font(.system(size: TextSize.large * scale, weight: .bold))
                    .lineLimit(index == current ? 2 : 1)
                    .minimumScaleFactor(0.8)
                    .scaleEffect(index == current ? 1 : 0.82, anchor: .leading)
                    .opacity(index == current ? 1 : index < current ? 0.28 : 0.42)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .clipped()
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.9), value: current)
    }
}

// MARK: - Barre de temps

private struct PlaybackBar: View {
    @ObservedObject private var musicManager = MusicManager.shared
    @Default(.showTrackTime) private var showTrackTime
    @Environment(\.notchScale) private var scale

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
                    color: .white,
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
            .font(.system(size: TextSize.caption * scale).monospacedDigit())
            .foregroundStyle(.white.opacity(0.7))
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
                .font(.system(size: TextSize.title * scale, weight: .semibold))
                .foregroundStyle(NotchTheme.onAccent)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 38 * scale, height: 38 * scale)
                .background(Circle().fill(.white))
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
            iconSize: TextSize.body * scale, action: action)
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
                    .font(.system(size: TextSize.title, weight: .medium))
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
