import EventKit
import EventKitUI
import Foundation
import Shared
import SwiftUI
import UserNotifications

/// Event reminders: a local notification 24 hours before (only on this iPhone, like on Android).
/// The events with a reminder are kept so the Profile tab can list them.
@MainActor
final class EventReminders: ObservableObject {
    static let shared = EventReminders()

    private struct Saved: Codable {
        let id: Int64
        let event: String
        let eventDate: String
        let startTime: String?
        let location: String?
    }

    private let key = "eventReminders"
    @Published private var saved: [Saved] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([Saved].self, from: data) {
            saved = list
        }
    }

    func isSet(_ id: Int64) -> Bool { saved.contains { $0.id == id } }

    /// The events with a reminder, as Event objects for the shared texts.
    var events: [Event] {
        saved.map {
            Event(id: $0.id, event: $0.event, eventDate: $0.eventDate, endDate: nil, startTime: $0.startTime,
                  location: $0.location, url: nil, details: nil, source: nil)
        }
    }

    /// Returns the text to show.
    func set(_ event: Event) async -> String {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return "Allow notifications in Settings to get reminders" }

        saved.removeAll { $0.id == event.id }
        saved.append(Saved(id: event.id, event: event.event, eventDate: event.eventDate,
                           startTime: event.startTime, location: event.location))
        store()

        guard let at = EventTimes.shared.reminderAtEpochSeconds(event: event, zoneId: nil)?.value else {
            return "Reminder saved"
        }
        let date = Date(timeIntervalSince1970: TimeInterval(at))
        guard date > Date() else { return "Reminder saved (the event is less than 24 hours away)" }

        let content = UNMutableNotificationContent()
        content.title = event.event
        content.body = [event.startTime.map { "Tomorrow at \(String($0.prefix(5)))" } ?? "Tomorrow", event.location]
            .compactMap { $0 }
            .joined(separator: " · ")
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date),
            repeats: false
        )
        try? await center.add(UNNotificationRequest(identifier: "event-\(event.id)", content: content, trigger: trigger))
        return "We'll remind you 24 hours before"
    }

    func remove(_ id: Int64) {
        saved.removeAll { $0.id == id }
        store()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["event-\(id)"])
    }

    private func store() {
        if let data = try? JSONEncoder().encode(saved) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// Apple's "New Event" screen, filled in; the user picks the calendar and saves.
struct CalendarEventEditor: UIViewControllerRepresentable {
    let event: Event

    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.editViewDelegate = context.coordinator

        let item = EKEvent(eventStore: store)
        item.title = event.event
        item.location = event.location
        item.notes = [event.details, event.url].compactMap { $0 }.joined(separator: "\n\n")
        if let link = event.url { item.url = URL(string: link) }
        if let times = EventTimes.shared.calendarTimes(event: event, zoneId: nil) {
            item.isAllDay = times.allDay
            item.startDate = Date(timeIntervalSince1970: TimeInterval(times.beginEpochSeconds))
            // all-day events end at the start of the next day; EventKit wants the last day
            let end = Date(timeIntervalSince1970: TimeInterval(times.endEpochSeconds))
            item.endDate = times.allDay ? end.addingTimeInterval(-1) : end
        }
        controller.event = item
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: () -> Void
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            dismiss()
        }
    }
}
