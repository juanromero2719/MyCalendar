import Foundation

/// Un bloque listo para dibujar en el horario semanal. Las posiciones están en
/// minutos desde la hora visible inicial, así la vista solo multiplica por la
/// altura de un minuto y no hace ningún cálculo de fechas al dibujar.
public struct PositionedEvent: Identifiable, Hashable, Sendable {
    /// Único por segmento: un evento que cruza la medianoche genera un segmento por día.
    public let id: String
    public let event: CalendarEvent
    public let dayIndex: Int
    public let startMinute: Int
    public let endMinute: Int
    /// Carril dentro de un grupo de eventos superpuestos (0-based) y total de carriles del grupo.
    public let lane: Int
    public let laneCount: Int

    public var durationMinutes: Int { endMinute - startMinute }
}

/// Distribución de una semana en la cuadrícula de 7 columnas. O(n log n), se
/// calcula una vez por cambio de datos o de semana, nunca dentro de `body`.
public struct WeekLayout: Equatable, Sendable {
    public let week: Week
    public let startHour: Int
    public let endHour: Int
    public let items: [PositionedEvent]

    public var visibleMinutes: Int { (endHour - startHour) * 60 }

    public init(events: [CalendarEvent], week: Week, startHour: Int, endHour: Int, calendar: Calendar) {
        precondition(startHour >= 0 && endHour <= 24 && endHour > startHour, "Rango de horas inválido")
        self.week = week
        self.startHour = startHour
        self.endHour = endHour

        let visible = (endHour - startHour) * 60
        // Inicio visible de cada día (respeta cambios de horario de verano).
        let dayStarts: [Date] = (0..<7).map { index in
            let day = week.day(index, calendar: calendar)
            return calendar.date(byAdding: .hour, value: startHour, to: day) ?? day
        }

        var perDay: [[Segment]] = Array(repeating: [], count: 7)
        for event in events where event.end > event.start {
            for index in 0..<7 {
                let origin = dayStarts[index]
                let startMinute = Int(event.start.timeIntervalSince(origin) / 60)
                let endMinute = Int((event.end.timeIntervalSince(origin) / 60).rounded(.up))
                let clampedStart = max(0, startMinute)
                let clampedEnd = min(visible, endMinute)
                // Mínimo 15 min de alto para que un evento corto siga siendo tocable.
                guard clampedEnd > clampedStart else { continue }
                perDay[index].append(Segment(event: event, start: clampedStart,
                                             end: max(clampedEnd, min(visible, clampedStart + 15))))
            }
        }

        var items: [PositionedEvent] = []
        items.reserveCapacity(events.count)
        for (dayIndex, segments) in perDay.enumerated() where !segments.isEmpty {
            items.append(contentsOf: Self.assignLanes(segments, dayIndex: dayIndex))
        }
        self.items = items
    }

    private struct Segment {
        let event: CalendarEvent
        let start: Int
        let end: Int
    }

    /// Agrupa eventos que se superponen y les asigna carriles para dibujarlos lado a lado.
    private static func assignLanes(_ segments: [Segment], dayIndex: Int) -> [PositionedEvent] {
        let sorted = segments.sorted { ($0.start, $1.end) < ($1.start, $0.end) }
        var result: [PositionedEvent] = []
        var cluster: [(segment: Segment, lane: Int)] = []
        var laneEnds: [Int] = []
        var clusterEnd = Int.min

        func flush() {
            let count = laneEnds.count
            for (segment, lane) in cluster {
                result.append(PositionedEvent(
                    id: "\(segment.event.id.uuidString)-\(dayIndex)",
                    event: segment.event, dayIndex: dayIndex,
                    startMinute: segment.start, endMinute: segment.end,
                    lane: lane, laneCount: count))
            }
            cluster.removeAll(keepingCapacity: true)
            laneEnds.removeAll(keepingCapacity: true)
        }

        for segment in sorted {
            if segment.start >= clusterEnd, !cluster.isEmpty { flush() }
            if let free = laneEnds.firstIndex(where: { $0 <= segment.start }) {
                laneEnds[free] = segment.end
                cluster.append((segment, free))
            } else {
                laneEnds.append(segment.end)
                cluster.append((segment, laneEnds.count - 1))
            }
            clusterEnd = cluster.count == 1 ? segment.end : max(clusterEnd, segment.end)
        }
        if !cluster.isEmpty { flush() }
        return result
    }
}

/// Índice de eventos por semana para no filtrar la lista completa en cada cambio de semana.
public struct EventIndex: Sendable {
    private var byWeek: [Date: [CalendarEvent]] = [:]

    public init(events: [CalendarEvent], calendar: Calendar) {
        for event in events {
            let first = Week(containing: event.start, calendar: calendar)
            byWeek[first.start, default: []].append(event)
            // Eventos que terminan en otra semana (p. ej. domingo 23:00 → lunes 01:00).
            let last = Week(containing: event.end.addingTimeInterval(-1), calendar: calendar)
            if last != first { byWeek[last.start, default: []].append(event) }
        }
    }

    public func events(in week: Week) -> [CalendarEvent] {
        byWeek[week.start] ?? []
    }
}
