import Foundation

/// Resumen de una semana para las barras de progreso y la pantalla de estadísticas.
public struct WeeklyStats: Equatable, Sendable {
    public struct DayStat: Equatable, Sendable, Identifiable {
        public let dayIndex: Int
        public let total: Int
        public let completed: Int
        public let scheduledMinutes: Int
        public var id: Int { dayIndex }
        public var pending: Int { total - completed }
        public var label: String { SpanishFormat.weekdaysShort[dayIndex] }
    }

    public struct KindStat: Equatable, Sendable, Identifiable {
        public let kind: EventKind
        public let total: Int
        public let completed: Int
        public let minutes: Int
        public var id: EventKind { kind }
    }

    public let total: Int
    public let completed: Int
    public let overdue: Int
    public let scheduledMinutes: Int
    public let perDay: [DayStat]
    /// Solo los tipos que tienen actividades, ordenados de más a menos.
    public let perKind: [KindStat]

    public var pending: Int { total - completed }
    public var fraction: Double { total == 0 ? 0 : Double(completed) / Double(total) }
    public var percent: Int { Int((fraction * 100).rounded()) }

    public static let empty = WeeklyStats(events: [], week: nil, now: Date(), calendar: .mondayFirst())

    /// Cuenta las actividades cuyo inicio cae dentro de la semana.
    public init(events: [CalendarEvent], week: Week?, now: Date, calendar: Calendar) {
        var dayTotals = Array(repeating: (total: 0, completed: 0, minutes: 0), count: 7)
        var kindTotals: [EventKind: (total: Int, completed: Int, minutes: Int)] = [:]
        var total = 0, completed = 0, overdue = 0, minutes = 0

        for event in events {
            guard let week, let day = week.dayIndex(of: event.start, calendar: calendar) else { continue }
            let duration = event.durationMinutes
            total += 1
            minutes += duration
            if event.isCompleted { completed += 1 }
            if event.isOverdue(now: now) { overdue += 1 }

            dayTotals[day].total += 1
            dayTotals[day].minutes += duration
            if event.isCompleted { dayTotals[day].completed += 1 }

            var k = kindTotals[event.kind] ?? (0, 0, 0)
            k.total += 1
            k.minutes += duration
            if event.isCompleted { k.completed += 1 }
            kindTotals[event.kind] = k
        }

        self.total = total
        self.completed = completed
        self.overdue = overdue
        self.scheduledMinutes = minutes
        self.perDay = dayTotals.enumerated().map {
            DayStat(dayIndex: $0.offset, total: $0.element.total, completed: $0.element.completed,
                    scheduledMinutes: $0.element.minutes)
        }
        self.perKind = kindTotals
            .map { KindStat(kind: $0.key, total: $0.value.total, completed: $0.value.completed, minutes: $0.value.minutes) }
            .sorted { ($0.total, $1.kind.rawValue) > ($1.total, $0.kind.rawValue) }
    }
}

/// Elemento de la lista "Próximos eventos".
public struct UpcomingItem: Identifiable, Hashable, Sendable {
    public let event: CalendarEvent
    /// "Entrega: Vie, 3 oct" o "Sáb, 4 oct • 13:00 – 14:00"
    public let subtitle: String
    /// "Hoy", "En 1 día", ...
    public let badge: String
    /// Entrega en menos de 48 h: se pinta en rojo / acento.
    public let isUrgent: Bool
    public var id: UUID { event.id }
}

public enum Upcoming {
    /// Próximas actividades no completadas, por fecha relevante (entrega o inicio).
    public static func items(from events: [CalendarEvent], now: Date, calendar: Calendar, limit: Int) -> [UpcomingItem] {
        events
            .filter { !$0.isCompleted && $0.relevantDate >= now }
            .sorted { $0.relevantDate < $1.relevantDate }
            .prefix(limit)
            .map { item(for: $0, now: now, calendar: calendar) }
    }

    public static func item(for event: CalendarEvent, now: Date, calendar: Calendar) -> UpcomingItem {
        let subtitle: String
        if let due = event.dueDate {
            subtitle = "Entrega: \(SpanishFormat.shortDate(due, calendar: calendar))"
        } else {
            subtitle = "\(SpanishFormat.shortDate(event.start, calendar: calendar)) • "
                + SpanishFormat.timeRange(event.start, event.end, calendar: calendar)
        }
        let urgent = event.dueDate.map { $0.timeIntervalSince(now) < 48 * 3600 } ?? false
        return UpcomingItem(event: event, subtitle: subtitle,
                            badge: SpanishFormat.relativeDays(from: now, to: event.relevantDate, calendar: calendar),
                            isUrgent: urgent)
    }
}
