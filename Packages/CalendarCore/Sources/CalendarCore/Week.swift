import Foundation

extension Calendar {
    /// Calendario gregoriano con semanas de lunes a domingo (ISO 8601).
    public static func mondayFirst(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        calendar.timeZone = timeZone
        return calendar
    }
}

/// Una semana identificada por su lunes a las 00:00 (en la zona horaria del calendario).
public struct Week: Hashable, Comparable, Sendable {
    public let start: Date

    public init(containing date: Date, calendar: Calendar) {
        let startOfDay = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: startOfDay)
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        self.start = calendar.date(byAdding: .day, value: -offset, to: startOfDay) ?? startOfDay
    }

    private init(start: Date) {
        self.start = start
    }

    public func day(_ index: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: index, to: start) ?? start
    }

    public func days(calendar: Calendar) -> [Date] {
        (0..<7).map { day($0, calendar: calendar) }
    }

    /// Lunes siguiente a las 00:00 (límite exclusivo).
    public func end(calendar: Calendar) -> Date {
        day(7, calendar: calendar)
    }

    public func adding(weeks: Int, calendar: Calendar) -> Week {
        Week(start: day(7 * weeks, calendar: calendar))
    }

    public func contains(_ date: Date, calendar: Calendar) -> Bool {
        date >= start && date < end(calendar: calendar)
    }

    /// 0 = lunes ... 6 = domingo, o `nil` si la fecha no está en esta semana.
    public func dayIndex(of date: Date, calendar: Calendar) -> Int? {
        guard let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day,
              (0..<7).contains(days)
        else { return nil }
        return days
    }

    public static func < (lhs: Week, rhs: Week) -> Bool { lhs.start < rhs.start }
}
