//
//  BoringCalendar.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 08/09/24.
//  Refait pour MyNotch : un petit mois à gauche, la journée choisie à droite, puis la fiche.
//

import Defaults
import EventKit
import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var calendarManager = CalendarManager.shared
    @State private var selectedDate = Date()
    @State private var openedEvent: EventModel?
    @Environment(\.notchScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Relire ces réglages ici met la liste à jour dès qu'ils changent.
    @Default(.hideCompletedReminders) private var hideCompletedReminders
    @Default(.hideAllDayEvents) private var hideAllDayEvents
    @Default(.showReminders) private var showReminders

    private var authorization: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }

    var body: some View {
        if authorization == .fullAccess {
            ZStack {
                if let openedEvent {
                    EventCard(event: openedEvent) { open(nil) }
                        .transition(.opacity.combined(with: .offset(x: 26)))
                } else {
                    HStack(spacing: 26 * scale) {
                        MonthView(selectedDate: $selectedDate).frame(width: 206 * scale)
                        DayView(date: selectedDate, events: visibleEvents) { open($0) }
                    }
                    .transition(.opacity.combined(with: .offset(x: -26)))
                }
            }
            .task(id: selectedDate) { await calendarManager.updateCurrentDate(selectedDate) }
            .onDisappear { vm.isHoveringCalendar = false }
        } else {
            NotchEmptyPane(
                icon: "calendar.badge.exclamationmark",
                message: "MyNotch needs access to your calendar",
                actionTitle: "Allow access", action: requestAccess)
        }
    }

    private func open(_ event: EventModel?) {
        withAnimation(reduceMotion ? nil : NotchTheme.openAnimation) { openedEvent = event }
    }

    private var visibleEvents: [EventModel] {
        calendarManager.events.filter { event in
            if case .reminder(let isCompleted) = event.type {
                return showReminders && (!isCompleted || !hideCompletedReminders)
            }
            return !(event.isAllDay && hideAllDayEvents)
        }
    }

    private func requestAccess() {
        guard authorization == .notDetermined else {
            // Déjà refusé : macOS ne repose pas la question, seul l'utilisateur peut changer d'avis.
            if let url = URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
            {
                NSWorkspace.shared.open(url)
            }
            return
        }
        Task {
            await calendarManager.checkCalendarAuthorization()
            await calendarManager.updateCurrentDate(selectedDate)
        }
    }
}

// MARK: - Mois

enum MonthGrid {
    /// Les cases d'un mois, vides avant le 1er : toujours des semaines entières.
    static func days(of month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
            let count = calendar.range(of: .day, in: .month, for: month)?.count
        else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let blanks = (weekday - calendar.firstWeekday + 7) % 7
        let days: [Date?] = (0..<count).map { calendar.date(byAdding: .day, value: $0, to: interval.start) }
        let cells = Array(repeating: nil, count: blanks) + days
        return cells + Array(repeating: nil, count: (7 - cells.count % 7) % 7)
    }
}

private struct MonthView: View {
    @Binding var selectedDate: Date
    @ObservedObject private var calendarManager = CalendarManager.shared
    @State private var month = Date()
    /// Couleurs des agendas de chaque jour du mois, trois au plus.
    @State private var marks: [Date: [Color]] = [:]
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    private let calendar = Calendar.current

    private var weekdays: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols, first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    var body: some View {
        let cells = MonthGrid.days(of: month)
        let rows = cells.count / 7
        // Un mois de six semaines tient dans la même hauteur.
        let rowHeight: CGFloat = (rows > 5 ? 20.5 : 24) * scale
        VStack(spacing: 2 * scale) {
            HStack(spacing: 0) {
                Button { select(Date()) } label: {
                    Text(month.formatted(.dateTime.month(.wide).year()).localizedCapitalized)
                        .font(.system(size: TextSize.title * scale, weight: .bold)).lineLimit(1)
                }
                .buttonStyle(.plain)
                .help(Text("Today"))
                Spacer(minLength: 0)
                step("chevron.left", "Previous month", -1)
                step("chevron.right", "Next month", 1)
            }
            .padding(.leading, 7 * scale)
            .frame(height: 22 * scale)
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, symbol in
                    Text(verbatim: symbol).frame(maxWidth: .infinity)
                }
            }
            .font(.system(size: TextSize.caption * scale, weight: .medium))
            .foregroundStyle(NotchTheme.secondary)
            .frame(height: 14 * scale)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { column in
                            cell(cells[row * 7 + column]).frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: rowHeight)
                }
            }
            Spacer(minLength: 0)
        }
        .task(id: MonthKey(month: month, calendars: calendarManager.selectedCalendarIDs)) { await loadMarks() }
        .onChange(of: selectedDate) {
            if !calendar.isDate(selectedDate, equalTo: month, toGranularity: .month) { month = selectedDate }
        }
    }

    private struct MonthKey: Hashable {
        let month: Date
        let calendars: Set<String>
    }

    private func select(_ date: Date) {
        month = date
        selectedDate = date
    }

    private func step(_ icon: String, _ label: LocalizedStringKey, _ value: Int) -> some View {
        NotchIconButton(icon: icon, label: label, diameter: 22 * scale, iconSize: TextSize.caption * scale) {
            month = calendar.date(byAdding: .month, value: value, to: month) ?? month
        }
    }

    @ViewBuilder
    private func cell(_ day: Date?) -> some View {
        if let day {
            let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
            let isToday = calendar.isDateInToday(day)
            Button { selectedDate = day } label: {
                VStack(spacing: 1) {
                    Text(verbatim: "\(calendar.component(.day, from: day))")
                        .font(.system(size: TextSize.caption * scale, weight: isSelected || isToday ? .bold : .medium).monospacedDigit())
                        .foregroundStyle(isSelected ? NotchTheme.onAccent : (isToday ? accent : NotchTheme.text))
                    HStack(spacing: 2) {
                        ForEach(Array((marks[day] ?? []).enumerated()), id: \.offset) { _, color in
                            Circle().fill(isSelected ? NotchTheme.onAccent : color).frame(width: 3, height: 3)
                        }
                    }
                    .frame(height: 3)
                }
                .frame(width: 25 * scale, height: 20 * scale)
                .background(RoundedRectangle(cornerRadius: Radius.small * scale).fill(isSelected ? accent : .clear))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(day.formatted(date: .complete, time: .omitted)))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            Color.clear
        }
    }

    private func loadMarks() async {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return }
        let events = await calendarManager.events(from: interval.start, to: interval.end)
        guard !Task.isCancelled else { return }
        marks = events.filter { !$0.type.isReminder }.reduce(into: [:]) { result, event in
            // Un événement de plusieurs jours marque chacun d'eux.
            var day = calendar.startOfDay(for: max(event.start, interval.start))
            while day < min(event.end, interval.end) || day == calendar.startOfDay(for: event.start) {
                let color = Color(event.calendar.color)
                let known = result[day] ?? []
                if known.count < 3, !known.contains(color) { result[day] = known + [color] }
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return }
                day = next
            }
        }
    }
}

// MARK: - Journée

private struct DayView: View {
    let date: Date
    let events: [EventModel]
    let onOpen: (EventModel) -> Void
    @EnvironmentObject private var vm: BoringViewModel
    @Environment(\.notchScale) private var scale
    @Default(.autoScrollToNextEvent) private var autoScrollToNextEvent

    private var title: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInTomorrow(date) { return String(localized: "Tomorrow") }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide)).localizedCapitalized
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5 * scale) {
            Text(verbatim: title).font(.system(size: TextSize.title * scale, weight: .bold)).padding(.leading, 4)
                .frame(height: 19 * scale)
            if events.isEmpty {
                empty
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(systemName: "sun.max").font(.system(size: TextSize.large, weight: .light))
                .foregroundStyle(NotchTheme.secondary).padding(.bottom, 5)
            Text("Nothing planned").font(.system(size: TextSize.title * scale, weight: .bold))
            Text("The day is yours.").font(.system(size: TextSize.body * scale)).foregroundStyle(NotchTheme.secondary)
        }
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2 * scale) {
                    ForEach(events) { event in
                        EventRow(event: event) { onOpen(event) }.id(event.id)
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.05),
                        .init(color: .black, location: 0.88), .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
            }
            .onAppear { showNext(proxy) }
            .onChange(of: events.map(\.id)) { showNext(proxy) }
            // Faire défiler la liste ne doit pas fermer l'encoche.
            .onHover { vm.isHoveringCalendar = $0 }
        }
    }

    private func showNext(_ proxy: ScrollViewProxy) {
        guard autoScrollToNextEvent else { return }
        let next = events.first { !$0.isAllDay && $0.end > Date() } ?? events.last
        if let next { proxy.scrollTo(next.id, anchor: .top) }
    }
}

extension EventModel {
    var hours: String {
        if isAllDay { return String(localized: "All-day") }
        let start = start.formatted(date: .omitted, time: .shortened)
        return type.isReminder ? start : "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    /// « 14:00 – 15:30 · Bibliothèque », selon les infos choisies.
    var detail: String {
        [Defaults[.showEventHours] ? hours : "", Defaults[.showEventPlace] ? placeName ?? "" : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

private struct EventRow: View {
    let event: EventModel
    let onOpen: () -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var scale
    @Default(.showFullEventTitles) private var showFullEventTitles
    @Default(.showEventHours) private var showEventHours
    @Default(.showEventPlace) private var showEventPlace

    private var isCompleted: Bool {
        if case .reminder(let isCompleted) = event.type { return isCompleted }
        return false
    }

    private var isPast: Bool { isCompleted || (!event.type.isReminder && event.end < Date()) }

    var body: some View {
        HStack(spacing: 10 * scale) {
            if event.type.isReminder {
                ReminderToggle(isOn: completion, color: Color(event.calendar.color))
            } else {
                Capsule().fill(Color(event.calendar.color)).frame(width: 4, height: 30 * scale)
            }
            Button(action: onOpen) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title)
                            .font(.system(size: TextSize.body * scale, weight: .semibold))
                            .lineLimit(showFullEventTitles ? nil : 1)
                        if !event.detail.isEmpty {
                            Text(event.detail)
                                .font(.system(size: TextSize.body * scale).monospacedDigit())
                                .foregroundStyle(NotchTheme.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: TextSize.caption, weight: .bold))
                        .foregroundStyle(NotchTheme.secondary).opacity(isHovering ? 1 : 0)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 7).padding(.vertical, 5 * scale)
        .background(RoundedRectangle(cornerRadius: Radius.small).fill(.white.opacity(isHovering ? 0.08 : 0)))
        .opacity(isPast ? 0.5 : 1)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
    }

    private var completion: Binding<Bool> {
        Binding(
            get: { isCompleted },
            set: { newValue in
                Task {
                    await CalendarManager.shared.setReminderCompleted(
                        reminderID: event.id, completed: newValue)
                }
            })
    }
}

// MARK: - Fiche

/// Tout sur un rendez-vous, avec l'action utile en premier.
private struct EventCard: View {
    let event: EventModel
    let onBack: () -> Void
    @Environment(\.openURL) private var openURL
    @Environment(\.notchScale) private var scale
    private static let maximumNames = 3

    private var day: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(event.start) { return String(localized: "Today") }
        if calendar.isDateInTomorrow(event.start) { return String(localized: "Tomorrow") }
        return event.start.formatted(.dateTime.weekday(.wide).day().month(.wide)).localizedCapitalized
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12 * scale) {
            NotchIconButton(icon: "chevron.left", label: "Back", diameter: 28 * scale, iconSize: TextSize.body * scale, action: onBack)
            VStack(alignment: .leading, spacing: 0) {
                TimelineView(.everyMinute) { context in
                    HStack(spacing: 7) {
                        Circle().fill(Color(event.calendar.color)).frame(width: 7, height: 7)
                        if event.end < context.date {
                            Text("Finished")
                        } else if event.start <= context.date || event.isAllDay {
                            Text("Now")
                        } else {
                            Text(event.start, format: .relative(presentation: .numeric))
                        }
                    }
                }
                .font(.system(size: TextSize.body * scale, weight: .semibold)).foregroundStyle(NotchTheme.secondary)
                Text(event.title).font(.system(size: TextSize.large * scale, weight: .bold)).lineLimit(2)
                    .minimumScaleFactor(0.7).padding(.top, 3)
                Text(verbatim: ["\(day), \(event.hours)", event.placeName].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: TextSize.body * scale).monospacedDigit()).foregroundStyle(NotchTheme.secondary)
                    .lineLimit(2).padding(.top, 3)
                Spacer(minLength: 6)
                HStack(spacing: 8) {
                    if let action = event.action {
                        button(action.title, action.icon, isProminent: true) { openURL(action.url) }
                    }
                    if let url = event.calendarAppURL() {
                        button(
                            event.type.isReminder ? "Open in Reminders" : "Open in Calendar", "calendar",
                            isProminent: false) { openURL(url) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !event.participants.isEmpty { people.frame(width: 168 * scale, alignment: .leading) }
        }
        .padding(.bottom, 4)
    }

    private func button(
        _ title: LocalizedStringKey, _ icon: String, isProminent: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: TextSize.body * scale, weight: .semibold))
                .foregroundStyle(isProminent ? NotchTheme.onAccent : NotchTheme.text)
                .padding(.horizontal, 14).frame(height: 32 * scale)
                .background(Capsule().fill(.white.opacity(isProminent ? 0.96 : 0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
        .fixedSize()
    }

    private var people: some View {
        VStack(alignment: .leading, spacing: 5 * scale) {
            Label("\(event.participants.count) participants", systemImage: "person.2.fill")
                .foregroundStyle(NotchTheme.secondary).padding(.bottom, 2)
            ForEach(event.participants.prefix(Self.maximumNames), id: \.self) {
                Text(verbatim: $0.name).lineLimit(1)
            }
            if event.participants.count > Self.maximumNames {
                Text("and \(event.participants.count - Self.maximumNames) more").foregroundStyle(NotchTheme.secondary)
            }
        }
        .font(.system(size: TextSize.body * scale))
        .padding(.top, 4)
    }
}

struct ReminderToggle: View {
    @Binding var isOn: Bool
    var color: Color

    var body: some View {
        Button { isOn.toggle() } label: {
            Circle().strokeBorder(color, lineWidth: 2)
                .overlay { if isOn { Circle().fill(color).padding(3) } }
                .frame(width: 14, height: 14)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Mark as incomplete" : "Mark as complete")
    }
}
