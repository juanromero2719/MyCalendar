import Foundation
import Testing
@testable import CalendarCore

private let utc = TimeZone(identifier: "UTC")!
private let calendar = Calendar.mondayFirst(timeZone: utc)

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

private func event(_ title: String, _ start: Date, _ end: Date, kind: EventKind = .lecture,
                   due: Date? = nil, done: Bool = false) -> CalendarEvent {
    CalendarEvent(title: title, kind: kind, start: start, end: end, dueDate: due, isCompleted: done)
}

private func event(_ start: Date, _ end: Date, kind: EventKind = .lecture, due: Date? = nil) -> CalendarEvent {
    event("E", start, end, kind: kind, due: due)
}

@Suite struct WeekTests {
    @Test func semanaEmpiezaEnLunes() {
        // Viernes 4 de diciembre de 2026 → lunes 30 de noviembre.
        let week = Week(containing: date(2026, 12, 4, 15), calendar: calendar)
        #expect(week.start == date(2026, 11, 30))
        #expect(Week(containing: date(2026, 11, 30), calendar: calendar) == week)
        #expect(Week(containing: date(2026, 12, 6, 23, 59), calendar: calendar) == week)
    }

    @Test func navegacionEntreSemanas() {
        let week = Week(containing: date(2026, 12, 4), calendar: calendar)
        #expect(week.adding(weeks: 1, calendar: calendar).start == date(2026, 12, 7))
        #expect(week.adding(weeks: -1, calendar: calendar).start == date(2026, 11, 23))
        #expect(week.dayIndex(of: date(2026, 12, 6, 10), calendar: calendar) == 6)
        #expect(week.dayIndex(of: date(2026, 12, 7), calendar: calendar) == nil)
    }

    @Test func etiquetasDeRango() {
        let mockup = Week(containing: date(2025, 10, 2), calendar: calendar)
        #expect(SpanishFormat.weekRange(mockup, calendar: calendar) == "29 sep – 5 oct, 2025")
        let sameMonth = Week(containing: date(2026, 12, 9), calendar: calendar)
        #expect(SpanishFormat.weekRange(sameMonth, calendar: calendar) == "7 – 13 dic, 2026")
        let yearChange = Week(containing: date(2026, 12, 31), calendar: calendar)
        #expect(SpanishFormat.weekRange(yearChange, calendar: calendar) == "28 dic, 2026 – 3 ene, 2027")
    }

    @Test func formatos() {
        #expect(SpanishFormat.shortDate(date(2025, 10, 3), calendar: calendar) == "Vie, 3 oct")
        #expect(SpanishFormat.timeRange(date(2025, 10, 4, 8), date(2025, 10, 4, 9, 5), calendar: calendar) == "8:00 – 9:05")
        #expect(SpanishFormat.relativeDays(from: date(2025, 10, 2, 22), to: date(2025, 10, 3, 1), calendar: calendar) == "En 1 día")
        #expect(SpanishFormat.duration(minutes: 90) == "1 h 30 min")
        #expect(SpanishFormat.reminder(minutes: 1440) == "1 día antes")
        #expect(SpanishFormat.reminder(minutes: 15) == "15 min antes")
    }
}

@Suite struct LayoutTests {
    let week = Week(containing: date(2025, 9, 29), calendar: calendar)

    @Test func posicionaEnMinutosDesdeLaHoraInicial() throws {
        let layout = WeekLayout(events: [event(date(2025, 9, 29, 8), date(2025, 9, 29, 9))],
                                week: week, startHour: 7, endHour: 21, calendar: calendar)
        let item = try #require(layout.items.first)
        #expect(item.dayIndex == 0)
        #expect(item.startMinute == 60 && item.endMinute == 120)
        #expect(item.lane == 0 && item.laneCount == 1)
        #expect(layout.visibleMinutes == 14 * 60)
    }

    @Test func eventosSuperpuestosUsanCarriles() {
        let a = event("A", date(2025, 10, 1, 9), date(2025, 10, 1, 11))
        let b = event("B", date(2025, 10, 1, 10), date(2025, 10, 1, 12))
        let c = event("C", date(2025, 10, 1, 13), date(2025, 10, 1, 14))
        let layout = WeekLayout(events: [c, b, a], week: week, startHour: 7, endHour: 21, calendar: calendar)
        let byTitle = Dictionary(uniqueKeysWithValues: layout.items.map { ($0.event.title, $0) })
        #expect(byTitle["A"]?.lane == 0 && byTitle["A"]?.laneCount == 2)
        #expect(byTitle["B"]?.lane == 1 && byTitle["B"]?.laneCount == 2)
        #expect(byTitle["C"]?.lane == 0 && byTitle["C"]?.laneCount == 1)
    }

    @Test func recortaAlRangoVisibleYDivideMedianoche() {
        let late = event("Noche", date(2025, 10, 4, 20), date(2025, 10, 5, 8))
        let hidden = event("Madrugada", date(2025, 9, 30, 2), date(2025, 9, 30, 3))
        let layout = WeekLayout(events: [late, hidden], week: week, startHour: 7, endHour: 21, calendar: calendar)
        #expect(layout.items.count == 2)
        #expect(layout.items.allSatisfy { $0.event.title == "Noche" })
        #expect(layout.items.first { $0.dayIndex == 5 }?.endMinute == 14 * 60)
        #expect(layout.items.first { $0.dayIndex == 6 }?.startMinute == 0)
        #expect(Set(layout.items.map(\.id)).count == 2)
    }

    @Test func indicePorSemana() {
        let e1 = event(date(2025, 9, 29, 8), date(2025, 9, 29, 9))
        let e2 = event(date(2025, 10, 8, 8), date(2025, 10, 8, 9))
        let cross = event(date(2025, 10, 5, 23), date(2025, 10, 6, 1))
        let index = EventIndex(events: [e1, e2, cross], calendar: calendar)
        #expect(Set(index.events(in: week).map(\.id)) == [e1.id, cross.id])
        #expect(Set(index.events(in: week.adding(weeks: 1, calendar: calendar)).map(\.id)) == [e2.id, cross.id])
    }
}

@Suite struct StatsTests {
    let week = Week(containing: date(2025, 9, 29), calendar: calendar)

    @Test func datosDelMockupDan70PorCiento() {
        let events = SampleData.events(for: week, calendar: calendar)
        let stats = WeeklyStats(events: events, week: week, now: date(2025, 10, 2, 9), calendar: calendar)
        #expect(stats.total == 10)
        #expect(stats.completed == 7)
        #expect(stats.percent == 70)
        #expect(stats.perDay.count == 7)
        #expect(stats.perDay[0].total == 3)
        #expect(stats.perKind.first?.kind == .lecture)
    }

    @Test func cuentaVencidas() {
        let overdue = event(date(2025, 9, 29, 8), date(2025, 9, 29, 9), kind: .task, due: date(2025, 9, 30))
        let stats = WeeklyStats(events: [overdue], week: week, now: date(2025, 10, 1), calendar: calendar)
        #expect(stats.overdue == 1)
        #expect(WeeklyStats.empty.percent == 0)
    }

    @Test func proximosEventos() {
        let now = date(2025, 10, 2, 9)
        let items = Upcoming.items(from: SampleData.events(for: week, calendar: calendar), now: now,
                                   calendar: calendar, limit: 3)
        #expect(items.map(\.event.title) == ["Tarea de Programación", "Lectura", "Proyecto Final"])
        #expect(items[0].subtitle == "Entrega: Vie, 3 oct")
        #expect(items[0].badge == "En 1 día")
        #expect(items[0].isUrgent)
        #expect(items[1].subtitle == "Sáb, 4 oct • 18:00 – 19:00")
    }
}

@Suite struct TaskGroupingTests {
    // Jueves 3 de diciembre de 2026, 10:00.
    let now = date(2026, 12, 3, 10)

    @Test func agrupaPorFechaRelevante() {
        let events = [
            event("Vencida", date(2026, 12, 1, 8), date(2026, 12, 1, 9), kind: .task, due: date(2026, 12, 2)),
            event("Hoy", date(2026, 12, 3, 15), date(2026, 12, 3, 16)),
            event("Mañana", date(2026, 12, 4, 8), date(2026, 12, 4, 9)),
            event("Domingo", date(2026, 12, 6, 8), date(2026, 12, 6, 9)),
            event("Próxima", date(2026, 12, 9, 8), date(2026, 12, 9, 9)),
            event("Enero", date(2027, 1, 9, 8), date(2027, 1, 9, 9)),
            event("Hecha", date(2026, 12, 2, 8), date(2026, 12, 2, 9), done: true),
        ]
        let pending = TaskGrouping.sections(events: events, filter: .pending, kind: nil, now: now, calendar: calendar)
        #expect(pending.map(\.title) == ["Vencidas", "Hoy", "Mañana", "Esta semana", "Próxima semana", "Más adelante"])
        #expect(pending.flatMap(\.events).count == 6)

        let completed = TaskGrouping.sections(events: events, filter: .completed, kind: nil, now: now, calendar: calendar)
        #expect(completed.map(\.title) == ["Anteriores"])

        let tasksOnly = TaskGrouping.sections(events: events, filter: .all, kind: .task, now: now, calendar: calendar)
        #expect(tasksOnly.flatMap(\.events).map(\.title) == ["Vencida"])
    }
}

@Suite struct ContractTests {
    @Test func validacion() {
        let start = date(2026, 1, 1, 8)
        #expect(throws: EventValidationError.emptyTitle) { try event("  ", start, start.addingTimeInterval(60)).validate() }
        #expect(throws: EventValidationError.endBeforeStart) { try event("A", start, start).validate() }
        var withReminder = event("A", start, start.addingTimeInterval(60))
        withReminder.reminderMinutes = -5
        #expect(throws: EventValidationError.invalidReminder) { try withReminder.validate() }
    }

    @Test func idaYVueltaJSON() throws {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        var original = event("Proyecto", date(2026, 1, 1, 8), date(2026, 1, 1, 10), kind: .project, due: date(2026, 1, 2))
        original.location = EventLocation(name: "Biblioteca", latitude: 4.14, longitude: -73.63)
        original.updatedAt = date(2026, 1, 1)
        let decoded = try decoder.decode(CalendarEvent.self, from: encoder.encode(original))
        #expect(decoded == original)

        let json = String(decoding: try encoder.encode(UserSettings.default), as: UTF8.self)
        #expect(json.contains("\"theme\":\"default\""))
        #expect(try decoder.decode(EventKind.self, from: Data("\"class\"".utf8)) == .lecture)
    }
}
