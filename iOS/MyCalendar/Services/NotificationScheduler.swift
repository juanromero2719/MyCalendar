import CalendarCore
import Foundation
import UserNotifications

/// Programa avisos locales para las actividades con recordatorio. iOS permite
/// como máximo 64 pendientes, así que solo se programan los 60 más cercanos y se
/// recalculan (con un pequeño retraso que agrupa cambios seguidos) cada vez que cambian los datos.
@MainActor
final class NotificationScheduler {
    struct PlannedReminder: Sendable {
        let id: String
        let title: String
        let body: String
        let date: Date
    }

    static let maxPending = 60
    private var task: Task<Void, Never>?

    func reschedule(events: [CalendarEvent], enabled: Bool, now: Date, calendar: Calendar) {
        task?.cancel()
        let planned = enabled ? Self.plan(events: events, now: now, calendar: calendar) : []
        task = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            center.removeAllPendingNotificationRequests()
            for reminder in planned {
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = reminder.body
                content.sound = .default
                content.threadIdentifier = "events"
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger),
                           withCompletionHandler: nil)
            }
        }
    }

    static func plan(events: [CalendarEvent], now: Date, calendar: Calendar) -> [PlannedReminder] {
        events
            .compactMap { event -> PlannedReminder? in
                guard !event.isCompleted, let date = event.reminderDate, date > now else { return nil }
                let body: String
                if let due = event.dueDate {
                    body = "Entrega: \(SpanishFormat.shortDate(due, calendar: calendar)) a las \(SpanishFormat.time(due, calendar: calendar))"
                } else {
                    body = "\(SpanishFormat.shortDate(event.start, calendar: calendar)) • "
                        + SpanishFormat.timeRange(event.start, event.end, calendar: calendar)
                }
                return PlannedReminder(id: event.id.uuidString, title: event.title, body: body, date: date)
            }
            .sorted { $0.date < $1.date }
            .prefix(maxPending)
            .map { $0 }
    }

    nonisolated static func authorizationStatus() async -> UNAuthorizationStatus {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { @Sendable settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
    }

    @discardableResult
    nonisolated static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { @Sendable granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }
}
