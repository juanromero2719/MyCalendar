import Foundation

public enum TaskFilter: String, CaseIterable, Sendable, Identifiable {
    case pending
    case completed
    case all

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .pending: "Pendientes"
        case .completed: "Completadas"
        case .all: "Todas"
        }
    }
}

public struct TaskSection: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let events: [CalendarEvent]
}

/// Agrupa las actividades para la pestaña "Mis Tareas" según su fecha relevante.
public enum TaskGrouping {
    private enum Bucket: Int, CaseIterable {
        case overdue, past, today, tomorrow, thisWeek, nextWeek, later

        var title: String {
            switch self {
            case .overdue: "Vencidas"
            case .past: "Anteriores"
            case .today: "Hoy"
            case .tomorrow: "Mañana"
            case .thisWeek: "Esta semana"
            case .nextWeek: "Próxima semana"
            case .later: "Más adelante"
            }
        }
    }

    public static func sections(events: [CalendarEvent], filter: TaskFilter, kind: EventKind?,
                                now: Date, calendar: Calendar) -> [TaskSection] {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let dayAfter = calendar.date(byAdding: .day, value: 2, to: today) ?? today
        let week = Week(containing: now, calendar: calendar)
        let nextWeekStart = week.end(calendar: calendar)
        let nextWeekEnd = week.adding(weeks: 1, calendar: calendar).end(calendar: calendar)

        var buckets: [Bucket: [CalendarEvent]] = [:]
        for event in events {
            if let kind, event.kind != kind { continue }
            switch filter {
            case .pending where event.isCompleted: continue
            case .completed where !event.isCompleted: continue
            default: break
            }

            let date = event.relevantDate
            let bucket: Bucket
            if event.isOverdue(now: now) {
                bucket = .overdue
            } else if date < today {
                bucket = .past
            } else if date < tomorrow {
                bucket = .today
            } else if date < dayAfter {
                bucket = .tomorrow
            } else if date < nextWeekStart {
                bucket = .thisWeek
            } else if date < nextWeekEnd {
                bucket = .nextWeek
            } else {
                bucket = .later
            }
            buckets[bucket, default: []].append(event)
        }

        return Bucket.allCases.compactMap { bucket in
            guard var items = buckets[bucket], !items.isEmpty else { return nil }
            // Lo pasado, de más reciente a más antiguo; lo futuro, del más próximo al más lejano.
            if bucket == .past {
                items.sort { $0.relevantDate > $1.relevantDate }
            } else {
                items.sort { $0.relevantDate < $1.relevantDate }
            }
            return TaskSection(id: "\(bucket.rawValue)", title: bucket.title, events: items)
        }
    }
}
