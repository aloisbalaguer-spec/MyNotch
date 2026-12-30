//
//  ProfileHorizon.swift
//  MyNotch
//
//  L'horaire des profils, sous le ciel de l'heure. Les points se tirent ; chaque heure s'écrit aussi.
//

import Defaults
import SwiftUI

struct ProfileScheduleSection: View {
    @Default(.profileScheduleOn) private var isOn
    @Default(.profileHours) private var hours
    @Default(.notchProfiles) private var profiles

    var body: some View {
        let valid = ProfileSchedule.valid(hours)
        SettingsSwitch(
            title: "Profile by time of day", detail: "Changes by itself. A profile chosen by hand stays until the next time",
            isOn: Binding(get: { isOn }, set: { ProfileSchedule.shared.setOn($0) }))
        if isOn {
            ProfileHorizon(hours: valid, profiles: profiles).scaledPadding(.vertical, 14)
            ForEach(valid) { HourRow(hour: $0, profiles: profiles, canRemove: valid.count > 1) }
            SettingsRow(title: "Add a time", detail: "Or drag the dots on the sky") {
                NotchCapsuleButton(title: "Add") { ProfileSchedule.shared.add() }
                    .disabled(ProfileSchedule.freeMinute(valid) == nil)
            }
        }
    }
}

private struct HourRow: View {
    let hour: ProfileHour
    let profiles: [NotchProfile]
    let canRemove: Bool

    var body: some View {
        HStack(spacing: 10) {
            if let profile = profiles.first(where: { $0.id == hour.profileID }) {
                Image(systemName: profile.icon).scaledFont(TextSize.title, weight: .semibold)
                    .foregroundStyle(NotchProfiles.accent(of: profile))
                    .scaledFrame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: Radius.small).fill(NotchProfiles.accent(of: profile).opacity(0.15)))
                    .accessibilityHidden(true)
            }
            Picker("Profile", selection: Binding(
                get: { hour.profileID }, set: { ProfileSchedule.shared.update(hour, profileID: $0) })
            ) {
                ForEach(profiles) { Text(verbatim: $0.name).tag($0.id) }
            }
            .labelsHidden().pickerStyle(.menu).scaledControl()
            Spacer()
            Text("from").scaledFont(TextSize.body).foregroundStyle(NotchTheme.secondary)
            DatePicker("Start time", selection: time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.stepperField).labelsHidden().scaledControl()
            NotchIconButton(icon: "trash", label: "Delete", diameter: 28, iconSize: TextSize.body, tint: NotchTheme.secondary) {
                ProfileSchedule.shared.remove(hour)
            }
            .disabled(!canRemove).opacity(canRemove ? 1 : 0.3)
        }
        .scaledFrame(minHeight: SettingsStyle.rowHeight)
        .overlay(alignment: .bottom) { SettingsStyle.line.frame(height: 1) }
    }

    private var time: Binding<Date> {
        Binding(get: { HourFormat.date(hour.minute) }) { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            ProfileSchedule.shared.update(hour, minute: (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        }
    }
}

enum HourFormat {
    static func date(_ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    static func text(_ minute: Int) -> String { date(minute).formatted(date: .omitted, time: .shortened) }
}

struct ProfileHorizon: View {
    static let height: CGFloat = 204

    let hours: [ProfileHour]
    let profiles: [NotchProfile]
    /// Heure montrée à la place de l'heure réelle (contrôles).
    var fixedMinute: Int?

    /// Le point tiré et son heure : enregistré seulement au relâchement.
    @State private var drag: (id: UUID, minute: Int)?
    @Environment(\.settingsScale) private var scale

    private var inset: CGFloat { 26 * scale }
    private var track: CGFloat { 158 * scale }

    private var shown: [ProfileHour] {
        guard let drag else { return hours }
        return hours.map { $0.id == drag.id ? ProfileHour(id: $0.id, profileID: $0.profileID, minute: drag.minute) : $0 }
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: timeline.date)
            let now = fixedMinute ?? ((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
            GeometryReader { geo in scene(minute: drag?.minute ?? now, now: now, width: geo.size.width) }
        }
        .scaledFrame(height: Self.height)
        .clipShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        // Chaque heure se règle aussi, au clavier, dans les lignes au-dessous.
        .accessibilityHidden(true)
    }

    private func scene(minute: Int, now: Int, width: CGFloat) -> some View {
        let active = shown.last { $0.minute <= minute } ?? shown.last
        let next = shown.first { $0.minute > minute } ?? shown.first
        let profile = profiles.first { $0.id == active?.profileID }
        return ZStack(alignment: .topLeading) {
            SkyOfDay(hour: Double(minute) / 60, horizon: track - 26 * scale)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: profile?.name ?? "").scaledFont(TextSize.display, weight: .bold)
                if shown.count > 1, let next {
                    Text("\(HourFormat.text(minute)), until \(HourFormat.text(next.minute))").scaledFont(TextSize.body).opacity(0.85)
                }
            }
            .shadow(color: .black.opacity(0.35), radius: 5)
            .scaledPadding(.leading, 22).scaledPadding(.top, 16)
            bands(active: active, width: width)
            Circle().fill(.white).scaledFrame(width: 9, height: 9).overlay { Circle().stroke(.black.opacity(0.5), lineWidth: 2) }
                .position(x: x(now, width), y: track - 13 * scale)
            ForEach(shown) { handle($0, width: width) }
        }
        .foregroundStyle(.white)
        .coordinateSpace(name: "horizon")
    }

    private func x(_ minute: Int, _ width: CGFloat) -> CGFloat {
        inset + (width - 2 * inset) * CGFloat(minute) / CGFloat(ProfileSchedule.day)
    }

    private func color(_ hour: ProfileHour) -> Color {
        profiles.first { $0.id == hour.profileID }.map(NotchProfiles.accent(of:)) ?? .white
    }

    private func bands(active: ProfileHour?, width: CGFloat) -> some View {
        Canvas { context, _ in
            for (index, hour) in shown.enumerated() {
                let end = index + 1 < shown.count ? shown[index + 1].minute : ProfileSchedule.day
                var spans = [(hour.minute, end)]
                // La dernière plage continue après minuit.
                if index == shown.count - 1, let first = shown.first, first.minute > 0 { spans.append((0, first.minute)) }
                for span in spans {
                    let line = Path { path in
                        path.move(to: CGPoint(x: x(span.0, width), y: track))
                        path.addLine(to: CGPoint(x: x(span.1, width), y: track))
                    }
                    context.stroke(
                        line, with: .color(color(hour).opacity(hour.id == active?.id ? 1 : 0.5)),
                        style: StrokeStyle(lineWidth: 6 * scale, lineCap: .round))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func handle(_ hour: ProfileHour, width: CGFloat) -> some View {
        let isDragged = drag?.id == hour.id
        let icon = profiles.first { $0.id == hour.profileID }?.icon ?? "person.fill"
        return VStack(spacing: 5) {
            Circle().fill(color(hour)).scaledFrame(width: 24, height: 24)
                .overlay { Circle().strokeBorder(.white, lineWidth: 2.5) }
                .overlay { Image(systemName: icon).scaledFont(TextSize.caption, weight: .bold).foregroundStyle(NotchTheme.onAccent) }
                .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                .scaleEffect(isDragged ? 1.25 : 1)
            Text(verbatim: HourFormat.text(hour.minute)).scaledFont(TextSize.caption, weight: .semibold, isMonospaced: true).fixedSize()
                .offset(x: labelShift(x(hour.minute, width), width))
        }
        .scaledFrame(width: 34, height: 48, alignment: .top)
        .contentShape(Rectangle())
        .pointerStyleGrab(isActive: isDragged)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("horizon"))
                .onChanged { value in
                    guard hypot(value.translation.width, value.translation.height) > 2 || isDragged else { return }
                    let fraction = (value.location.x - inset) / max(1, width - 2 * inset)
                    drag = (hour.id, Self.minute(at: fraction, for: hour, among: hours))
                }
                .onEnded { _ in
                    if let drag { ProfileSchedule.shared.update(hour, minute: drag.minute) }
                    withAnimation(.easeOut(duration: 0.25)) { drag = nil }
                }
        )
        .position(x: x(hour.minute, width), y: track + 12 * scale)
        .animation(.easeOut(duration: 0.15), value: isDragged)
    }

    private func labelShift(_ x: CGFloat, _ width: CGFloat) -> CGFloat { min(max(x, 32 * scale), width - 32 * scale) - x }

    /// Au quart d'heure, sans jamais dépasser le point voisin.
    static func minute(at fraction: CGFloat, for hour: ProfileHour, among hours: [ProfileHour]) -> Int {
        let step = ProfileSchedule.step
        let wanted = Int((Double(fraction) * Double(ProfileSchedule.day) / Double(step)).rounded()) * step
        let lower = hours.last { $0.minute < hour.minute }.map { $0.minute + step } ?? 0
        let upper = hours.first { $0.minute > hour.minute }.map { $0.minute - step } ?? ProfileSchedule.day - step
        return min(max(wanted, lower), max(lower, upper))
    }
}

private extension View {
    @ViewBuilder
    func pointerStyleGrab(isActive: Bool) -> some View {
        if #available(macOS 15, *) { pointerStyle(isActive ? .grabActive : .grabIdle) } else { self }
    }
}

/// Le ciel d'une heure : le soleil traverse le panneau, puis la lune.
struct SkyOfDay: View {
    let hour: Double
    let horizon: CGFloat

    private static let colors: [(hour: Double, top: UInt32, bottom: UInt32)] = [
        (0, 0x070B22, 0x1A2150), (5.5, 0x151A42, 0x4B4075), (7, 0x3A5191, 0xE39A7C), (9, 0x4583C9, 0xB7D3E6),
        (14, 0x3C7AC4, 0xA5CBE6), (17.5, 0x46659F, 0xF0B27C), (19.5, 0x33386F, 0xD9736B), (21.5, 0x171B45, 0x54416F),
        (24, 0x070B22, 0x1A2150),
    ]
    private static let sunrise = 6.5, sunset = 20.0

    var body: some View {
        let isDay = hour >= Self.sunrise && hour < Self.sunset
        let part = isDay
            ? (hour - Self.sunrise) / (Self.sunset - Self.sunrise)
            : (hour + 24 - Self.sunset).truncatingRemainder(dividingBy: 24) / (24 - Self.sunset + Self.sunrise)
        let sky = Self.sky(hour)
        GeometryReader { geo in
            let size = geo.size
            let place = CGPoint(x: size.width * (0.1 + 0.8 * part), y: horizon + 8 - sin(.pi * part) * (horizon - 32))
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [sky.top.color, sky.bottom.color], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.82))
                stars.opacity(isDay ? 0 : min(1, part * 5, (1 - part) * 5))
                RadialGradient(colors: [.white.opacity(isDay ? 0.5 : 0.2), .clear], center: .center, startRadius: 0, endRadius: 58)
                    .scaledFrame(width: 116, height: 116).position(place)
                Group {
                    if isDay {
                        Circle().fill(Color(rgb: 0xFFF1CF)).scaledFrame(width: 32, height: 32)
                    } else {
                        Image(systemName: "moon.fill").scaledFont(TextSize.display).foregroundStyle(Color(rgb: 0xF3F1FF))
                    }
                }
                .position(place)
                hill([0.88, 0.72, 0.84, 0.70], width: size.width).fill(sky.bottom.mix(0x0A0D1C, by: 0.66).color)
                hill([0.92, 0.86, 0.95, 0.84], width: size.width, lift: 20).fill(sky.bottom.mix(0x070912, by: 0.84).color)
            }
        }
    }

    private var stars: some View {
        Canvas { context, size in
            for index in 0..<56 {
                // Réparties de même à toutes les largeurs, sans former de rangées.
                let x = (Double(index) * 0.7549).truncatingRemainder(dividingBy: 1) * size.width
                let y = 6 + (Double(index) * 0.5698).truncatingRemainder(dividingBy: 1) * max(1, horizon - 20)
                let radius = 0.6 + Double(index % 3) * 0.35
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: 2 * radius, height: 2 * radius)), with: .color(.white.opacity(0.7)))
            }
        }
    }

    private func hill(_ heights: [CGFloat], width: CGFloat, lift: CGFloat = 0) -> Path {
        Path { path in
            let base = horizon * 1.18 + lift, width = max(1000, width)
            path.move(to: CGPoint(x: 0, y: base * heights[0]))
            path.addCurve(
                to: CGPoint(x: width, y: base * heights[3]), control1: CGPoint(x: width * 0.26, y: base * heights[1] - 14),
                control2: CGPoint(x: width * 0.56, y: base * heights[2] + 16))
            path.addLine(to: CGPoint(x: width, y: 400))
            path.addLine(to: CGPoint(x: 0, y: 400))
            path.closeSubpath()
        }
    }

    private static func sky(_ hour: Double) -> (top: SkyTint, bottom: SkyTint) {
        let index = max(1, colors.firstIndex { $0.hour > hour } ?? colors.count - 1)
        let a = colors[index - 1], b = colors[index]
        let part = (hour - a.hour) / (b.hour - a.hour)
        return (SkyTint(a.top).mix(b.top, by: part), SkyTint(a.bottom).mix(b.bottom, by: part))
    }
}

/// Couleur mélangeable avant macOS 15.
struct SkyTint {
    let red: Double, green: Double, blue: Double

    init(_ rgb: UInt32) { self.init(Double((rgb >> 16) & 0xFF) / 255, Double((rgb >> 8) & 0xFF) / 255, Double(rgb & 0xFF) / 255) }
    private init(_ red: Double, _ green: Double, _ blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

    func mix(_ rgb: UInt32, by part: Double) -> SkyTint {
        let other = SkyTint(rgb)
        return SkyTint(red + (other.red - red) * part, green + (other.green - green) * part, blue + (other.blue - blue) * part)
    }

    var color: Color { Color(red: red, green: green, blue: blue) }
}
