import Foundation

/// Formato de fechas en español, sin `DateFormatter`: es determinista (no depende
/// del idioma del dispositivo) y mucho más barato al dibujar el horario.
public enum SpanishFormat {
    public static let monthsShort = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]
    public static let monthsLong = ["enero", "febrero", "marzo", "abril", "mayo", "junio",
                                    "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
    /// Lunes primero, igual que el horario.
    public static let weekdaysShort = ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"]

    /// 0 = lunes ... 6 = domingo.
    public static func mondayIndex(_ date: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }

    public static func weekdayShort(_ date: Date, calendar: Calendar) -> String {
        weekdaysShort[mondayIndex(date, calendar: calendar)]
    }

    /// "3 oct"
    public static func dayMonth(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.day, .month], from: date)
        return "\(c.day ?? 1) \(monthsShort[(c.month ?? 1) - 1])"
    }

    /// "Vie, 3 oct"
    public static func shortDate(_ date: Date, calendar: Calendar) -> String {
        "\(weekdayShort(date, calendar: calendar)), \(dayMonth(date, calendar: calendar))"
    }

    /// "diciembre 2026"
    public static func monthYear(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.month, .year], from: date)
        return "\(monthsLong[(c.month ?? 1) - 1]) \(c.year ?? 0)"
    }

    /// "8:00"
    public static func time(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let minute = c.minute ?? 0
        return "\(c.hour ?? 0):\(minute < 10 ? "0" : "")\(minute)"
    }

    /// "8:00 – 9:00"
    public static func timeRange(_ start: Date, _ end: Date, calendar: Calendar) -> String {
        "\(time(start, calendar: calendar)) – \(time(end, calendar: calendar))"
    }

    /// "7:00" para las etiquetas de hora del horario.
    public static func hourLabel(_ hour: Int) -> String { "\(hour):00" }

    /// "29 sep – 5 oct, 2025", "1 – 7 dic, 2026" o "29 dic, 2025 – 4 ene, 2026".
    public static func weekRange(_ week: Week, calendar: Calendar) -> String {
        let first = week.start
        let last = week.day(6, calendar: calendar)
        let a = calendar.dateComponents([.day, .month, .year], from: first)
        let b = calendar.dateComponents([.day, .month, .year], from: last)
        let aMonth = monthsShort[(a.month ?? 1) - 1]
        let bMonth = monthsShort[(b.month ?? 1) - 1]
        let aDay = a.day ?? 1, bDay = b.day ?? 1
        let aYear = a.year ?? 0, bYear = b.year ?? 0

        if aYear != bYear {
            return "\(aDay) \(aMonth), \(aYear) – \(bDay) \(bMonth), \(bYear)"
        }
        if a.month != b.month {
            return "\(aDay) \(aMonth) – \(bDay) \(bMonth), \(bYear)"
        }
        return "\(aDay) – \(bDay) \(bMonth), \(bYear)"
    }

    /// Diferencia en días de calendario: "Hoy", "En 1 día", "En 3 días", "Hace 2 días".
    public static func relativeDays(from now: Date, to date: Date, calendar: Calendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return "Hoy"
        case 1: return "En 1 día"
        case 2...: return "En \(days) días"
        case -1: return "Ayer"
        default: return "Hace \(-days) días"
        }
    }

    /// "45 min", "2 h", "1 h 30 min"
    public static func duration(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m) min"
        case (_, 0): return "\(h) h"
        default: return "\(h) h \(m) min"
        }
    }

    /// Texto para un recordatorio: "Sin aviso", "Al momento", "15 min antes", "1 día antes".
    public static func reminder(minutes: Int?) -> String {
        guard let minutes else { return "Sin aviso" }
        switch minutes {
        case 0: return "Al momento"
        case 1440: return "1 día antes"
        case let m where m % 1440 == 0: return "\(m / 1440) días antes"
        case let m where m % 60 == 0: return "\(m / 60) h antes"
        default: return "\(minutes) min antes"
        }
    }
}
