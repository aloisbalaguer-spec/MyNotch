//
//  BoringCalendar.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 08/09/24.
//  Refait pour MyNotch : la semaine à gauche, la journée choisie à droite.
//

import Defaults
import EventKit
import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var calendarManager = CalendarManager.shared
    @State private var selectedDate = Date()
    @Environment(\.notchScale) private var scale

    // Relire ces réglages ici met la liste à jour dès qu'ils changent.
    @Default(.hideCompletedReminders) private var hideCompletedReminders
    @Default(.hideAllDayEvents) private var hideAllDayEvents
    @Default(.showReminders) private var showReminders
    @Default(.calendarLayout) private var layout

    private var authorization: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }

    var body: some View {
        if authorization == .fullAccess {
            Group {
                switch layout {
                case .week:
                    HStack(spacing: 22 * scale) {
                        WeekView(selectedDate: $selectedDate).frame(width: 176 * scale)
                        eventList
                    }
                case .list:
                    eventList
                case .next:
                    NextEventView(event: nextEvent)
                }
            }
            // Ces présentations n'ont pas de choix du jour : elles montrent aujourd'hui.
            .onChange(of: layout) { if layout != .week { selectedDate = Date() } }
            .task(id: selectedDate) { await calendarManager.updateCurrentDate(selectedDate) }
            .onDisappear { vm.isHoveringCalendar = false }
        } else {
            NotchEmptyPane(
                icon: "calendar.badge.exclamationmark",
                message: "MyNotch needs access to your calendar",
                actionTitle: "Allow access", action: requestAccess)
        }
    }

    private var eventList: some View {
        EventListView(events: visibleEvents)
            // Faire défiler la liste ne doit pas fermer l'encoche.
            .onHover { vm.isHoveringCalendar = $0 }
    }

    private var nextEvent: EventModel? {
        visibleEvents.filter { !$0.isAllDay && $0.end > Date() }.min { $0.start < $1.start }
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

private struct NextEventView: View {
    let event: EventModel?
    @Environment(\.notchScale) private var scale

    var body: some View {
        if let event {
            TimelineView(.everyMinute) { context in
                VStack(alignment: .leading, spacing: 4 * scale) {
                    Group {
                        if event.start > context.date {
                            Text(event.start, format: .relative(presentation: .numeric))
                        } else {
                            Text("Now")
                        }
                    }
                    .font(.system(size: 14 * scale))
                    .foregroundStyle(NotchTheme.secondary)
                    Text(event.title)
                        .font(.system(size: 34 * scale, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(event.detail)
                        .font(.system(size: 14 * scale).monospacedDigit())
                        .foregroundStyle(NotchTheme.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        } else {
            NotchEmptyPane(icon: "calendar", message: "Nothing planned")
        }
    }
}

private struct WeekView: View {
    @Binding var selectedDate: Date
    @Environment(\.notchScale) private var scale
    @Environment(\.notchAccent) private var accent

    private var days: [Date] {
        let calendar = Calendar.current
        guard let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * scale) {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(selectedDate.formatted(.dateTime.month(.wide)).localizedCapitalized)
                        .font(.system(size: 14 * scale))
                        .foregroundStyle(NotchTheme.secondary)
                    Text(selectedDate.formatted(.dateTime.weekday(.abbreviated).day()).localizedCapitalized)
                        .font(.system(size: 32 * scale, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                weekButton("chevron.left", "Previous week", by: -7)
                weekButton("chevron.right", "Next week", by: 7)
            }
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in dayButton(day) }
            }
        }
    }

    private func weekButton(_ icon: String, _ label: LocalizedStringKey, by days: Int) -> some View {
        NotchIconButton(icon: icon, label: label, diameter: 22 * scale, iconSize: 10 * scale) {
            selectedDate = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) ?? selectedDate
        }
    }

    private func dayButton(_ day: Date) -> some View {
        let isSelected = Calendar.current.isDate(day, inSameDayAs: selectedDate)
        let isToday = Calendar.current.isDateInToday(day)
        return Button { selectedDate = day } label: {
            VStack(spacing: 3 * scale) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .foregroundStyle(NotchTheme.secondary)
                Text(day.formatted(.dateTime.day()))
                    .fontWeight(isSelected || isToday ? .bold : .regular)
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? NotchTheme.onAccent : (isToday ? accent : NotchTheme.text))
                    .frame(width: 22 * scale, height: 18 * scale)
                    .background(Capsule().fill(isSelected ? accent : .clear))
            }
            .font(.system(size: 11.5 * scale))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(day.formatted(date: .complete, time: .omitted)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct EventListView: View {
    let events: [EventModel]
    @Default(.autoScrollToNextEvent) private var autoScrollToNextEvent
    @Environment(\.notchScale) private var scale

    var body: some View {
        if events.isEmpty {
            Text("Nothing planned")
                .font(.system(size: 14 * scale))
                .foregroundStyle(NotchTheme.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 8 * scale) {
                            ForEach(events) { EventRow(event: $0).id($0.id) }
                        }
                        // Peu d'événements : centrés, comme la colonne de gauche.
                        .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .leading)
                    }
                    .scrollIndicators(.never)
                    .scrollBounceBehavior(.basedOnSize)
                    .onAppear { showNext(proxy) }
                    .onChange(of: events.map(\.id)) { showNext(proxy) }
                }
            }
        }
    }

    private func showNext(_ proxy: ScrollViewProxy) {
        guard autoScrollToNextEvent else { return }
        let next = events.first { !$0.isAllDay && $0.end > Date() } ?? events.last
        if let next { proxy.scrollTo(next.id, anchor: .top) }
    }
}

extension EventModel {
    /// « 14:00 – 15:30 · Bibliothèque », selon les infos choisies.
    var detail: String {
        var hours = ""
        if isAllDay {
            hours = String(localized: "All-day")
        } else if type.isReminder {
            hours = start.formatted(date: .omitted, time: .shortened)
        } else {
            let end = end.formatted(date: .omitted, time: .shortened)
            hours = "\(start.formatted(date: .omitted, time: .shortened)) – \(end)"
        }
        return [Defaults[.showEventHours] ? hours : "", Defaults[.showEventPlace] ? location ?? "" : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct EventRow: View {
    let event: EventModel
    @Environment(\.openURL) private var openURL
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
        HStack(spacing: 9 * scale) {
            if event.type.isReminder {
                ReminderToggle(isOn: completion, color: Color(event.calendar.color))
            } else {
                Capsule().fill(Color(event.calendar.color)).frame(width: 3, height: 28 * scale)
            }
            Button {
                if let url = event.calendarAppURL() { openURL(url) }
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title)
                        .font(.system(size: 13 * scale, weight: .semibold))
                        .lineLimit(showFullEventTitles ? nil : 1)
                    if !event.detail.isEmpty {
                        Text(event.detail)
                            .font(.system(size: 12 * scale).monospacedDigit())
                            .foregroundStyle(NotchTheme.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .opacity(isPast ? 0.5 : 1)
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

struct ReminderToggle: View {
    @Binding var isOn: Bool
    var color: Color

    var body: some View {
        Button(action: {
            isOn.toggle()
        }) {
            ZStack {
                // Outer ring
                Circle()
                    .strokeBorder(color, lineWidth: 2)
                    .frame(width: 14, height: 14)
                // Inner fill
                if isOn {
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                }
                Circle()
                    .fill(Color.black.opacity(0.001))
                    .frame(width: 14, height: 14)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .padding(0)
        .accessibilityLabel(isOn ? "Mark as incomplete" : "Mark as complete")
    }
}
