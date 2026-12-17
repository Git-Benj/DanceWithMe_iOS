import Shared
import SwiftUI

/// Month calendar with a dot on days with events; tapping a day shows its events.
struct EventCalendarView: View {
    let events: [Event]

    @State private var month = Calendar.current.dateComponents([.year, .month], from: Date())
    @State private var selectedDay: DayEvents?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        let year = Int32(month.year ?? 2026)
        let monthNumber = Int32(month.month ?? 1)
        let firstWeekday = Int(MonthCalendar.shared.firstWeekday(year: year, month: monthNumber))
        let days = Int(MonthCalendar.shared.daysInMonth(year: year, month: monthNumber))
        let today = Dates.shared.todayIso()

        VStack(spacing: 12) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(!canShift(-1))
                    .accessibilityLabel("Previous month")
                Text(MonthCalendar.shared.title(year: year, month: monthNumber))
                    .font(.headline)
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity)
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(!canShift(1))
                    .accessibilityLabel("Next month")
            }

            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"], id: \.self) { name in
                    Text(name).font(.caption.weight(.medium))
                }
                ForEach(0..<(firstWeekday - 1), id: \.self) { index in
                    Color.clear.frame(height: 44).id("blank-\(index)")
                }
                ForEach(1...days, id: \.self) { day in
                    let iso = MonthCalendar.shared.isoDate(year: year, month: monthNumber, day: Int32(day))
                    let dayEvents = EventTimes.shared.eventsOn(events: events, isoDate: iso)
                    Button {
                        if !dayEvents.isEmpty {
                            selectedDay = DayEvents(title: Dates.shared.formatDate(isoDate: iso), events: dayEvents)
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Text("\(day)").foregroundStyle(.primary)
                            Circle()
                                .fill(dayEvents.isEmpty ? Color.clear : Palette.accent)
                                .frame(width: 6, height: 6)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(iso == today ? Palette.accent.opacity(0.15) : Color(.secondarySystemBackground))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $selectedDay) { day in
            NavigationStack {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(day.events) { EventCard(event: $0) }
                    }
                    .padding()
                }
                .navigationTitle(day.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { selectedDay = nil } }
                }
            }
        }
    }

    /// from last month up to six months ahead
    private func canShift(_ by: Int) -> Bool {
        let calendar = Calendar.current
        guard let current = calendar.date(from: month),
              let target = calendar.date(byAdding: .month, value: by, to: current) else { return false }
        let now = calendar.date(from: calendar.dateComponents([.year, .month], from: Date())) ?? Date()
        let months = calendar.dateComponents([.month], from: now, to: target).month ?? 0
        return months >= -1 && months <= 6
    }

    private func shift(_ by: Int) {
        let calendar = Calendar.current
        if let current = calendar.date(from: month), let target = calendar.date(byAdding: .month, value: by, to: current) {
            month = calendar.dateComponents([.year, .month], from: target)
        }
    }
}

struct DayEvents: Identifiable {
    let title: String
    let events: [Event]
    var id: String { title }
}

struct EventCard: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var reminders = EventReminders.shared

    let event: Event

    @State private var addToCalendar = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(event.event).font(.headline)
            let time = EventTimes.shared.timeLine(event: event)
            if !time.isEmpty {
                Label(time, systemImage: "clock").font(.subheadline)
            }
            if let location = event.location {
                Label(location, systemImage: "mappin.and.ellipse").font(.subheadline)
            }
            if let details = event.details, !details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
            }
            if let link = event.url, let url = URL(string: link) {
                Link(event.source.map { "More info (\($0))" } ?? "More info", destination: url)
                    .font(.subheadline)
            }
            HStack {
                if reminders.isSet(event.id) {
                    Button {
                        reminders.remove(event.id)
                    } label: {
                        Label("Reminder", systemImage: "bell.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button {
                        Task {
                            let result = await reminders.set(event)
                            app.show(result)
                        }
                    } label: {
                        Label("Remind", systemImage: "bell").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                Button {
                    addToCalendar = true
                } label: {
                    Label("Calendar", systemImage: "calendar.badge.plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
        .sheet(isPresented: $addToCalendar) {
            CalendarEventEditor(event: event)
                .ignoresSafeArea()
        }
    }
}
