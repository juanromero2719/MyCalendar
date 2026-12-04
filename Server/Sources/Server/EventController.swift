import CalendarCore
import Foundation
import Hummingbird
import Logging
import PostgresNIO

/// CRUD de actividades del usuario autenticado. Todas las consultas filtran por
/// `user_id`, así un usuario nunca puede leer ni modificar eventos ajenos.
///
/// GET    /api/events?from=…&to=…      eventos que se cruzan con el rango
/// GET    /api/events/changes?since=…  sincronización incremental (incluye borrados)
/// PUT    /api/events/{id}             crear o actualizar (id generado por la app)
/// PATCH  /api/events/{id}/completion  marcar como completada o pendiente
/// DELETE /api/events/{id}             borrado lógico
struct EventController {
    let database: PostgresClient
    let logger: Logger

    private static let columns = """
        id, title, notes, kind, starts_at, ends_at, due_at, is_completed, completed_at,
        location_name, latitude, longitude, reminder_minutes, updated_at
        """
    private typealias Row = (UUID, String, String, String, Date, Date, Date?, Bool, Date?,
                             String?, Double?, Double?, Int32?, Date)
    private static let maxRange: TimeInterval = 400 * 86_400

    func addRoutes(to group: RouterGroup<AppRequestContext>) {
        group.get(use: list)
        group.get("changes", use: changes)
        group.put(":id", use: upsert)
        group.patch(":id/completion", use: setCompletion)
        group.delete(":id", use: delete)
    }

    @Sendable func list(_ request: Request, context: AppRequestContext) async throws -> EventChanges {
        let userID = try context.requireUser()
        guard let from = Self.date(request, "from"), let to = Self.date(request, "to"),
              to > from, to.timeIntervalSince(from) <= Self.maxRange
        else { throw HTTPError(.badRequest, message: "Parámetros from/to inválidos (ISO 8601, máximo 400 días)") }

        let rows = try await database.query("""
            SELECT \(unescaped: Self.columns) FROM events
            WHERE user_id = \(userID) AND deleted_at IS NULL AND starts_at < \(to) AND ends_at > \(from)
            ORDER BY starts_at
            """, logger: logger)
        var events: [CalendarEvent] = []
        for try await row in rows.decode(Row.self) { events.append(Self.event(from: row)) }
        return EventChanges(events: events, deletedIDs: [], serverTime: Date())
    }

    @Sendable func changes(_ request: Request, context: AppRequestContext) async throws -> EventChanges {
        let userID = try context.requireUser()
        let serverTime = Date()
        var events: [CalendarEvent] = []
        var deleted: [UUID] = []

        if let since = Self.date(request, "since") {
            let rows = try await database.query("""
                SELECT \(unescaped: Self.columns), deleted_at FROM events
                WHERE user_id = \(userID) AND updated_at > \(since)
                ORDER BY updated_at
                """, logger: logger)
            for try await (id, title, notes, kind, start, end, due, done, doneAt, place, lat, lon, reminder, updated, deletedAt)
                in rows.decode((UUID, String, String, String, Date, Date, Date?, Bool, Date?,
                                String?, Double?, Double?, Int32?, Date, Date?).self) {
                if deletedAt != nil {
                    deleted.append(id)
                } else {
                    events.append(Self.event(from: (id, title, notes, kind, start, end, due, done, doneAt,
                                                    place, lat, lon, reminder, updated)))
                }
            }
        } else {
            // Primera sincronización: todo lo vivo.
            let rows = try await database.query("""
                SELECT \(unescaped: Self.columns) FROM events
                WHERE user_id = \(userID) AND deleted_at IS NULL
                ORDER BY starts_at
                """, logger: logger)
            for try await row in rows.decode(Row.self) { events.append(Self.event(from: row)) }
        }
        return EventChanges(events: events, deletedIDs: deleted, serverTime: serverTime)
    }

    @Sendable func upsert(_ request: Request, context: AppRequestContext) async throws -> CalendarEvent {
        let userID = try context.requireUser()
        let id = try Self.id(context)
        var event = try await request.decode(as: CalendarEvent.self, context: context)
        guard event.id == id else { throw HTTPError(.badRequest, message: "El id del cuerpo no coincide con la URL") }
        try event.validate()
        if event.isCompleted, event.completedAt == nil { event.completedAt = Date() }
        if !event.isCompleted { event.completedAt = nil }

        let title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = event.kind.rawValue
        let reminder = event.reminderMinutes.map(Int32.init)
        let place = event.location?.name
        let lat = event.location?.latitude
        let lon = event.location?.longitude

        let rows = try await database.query("""
            INSERT INTO events (id, user_id, title, notes, kind, starts_at, ends_at, due_at, is_completed,
                                completed_at, location_name, latitude, longitude, reminder_minutes)
            VALUES (\(id), \(userID), \(title), \(event.notes), \(kind), \(event.start), \(event.end), \(event.dueDate),
                    \(event.isCompleted), \(event.completedAt), \(place), \(lat), \(lon), \(reminder))
            ON CONFLICT (id) DO UPDATE SET
                title = EXCLUDED.title, notes = EXCLUDED.notes, kind = EXCLUDED.kind,
                starts_at = EXCLUDED.starts_at, ends_at = EXCLUDED.ends_at, due_at = EXCLUDED.due_at,
                is_completed = EXCLUDED.is_completed, completed_at = EXCLUDED.completed_at,
                location_name = EXCLUDED.location_name, latitude = EXCLUDED.latitude,
                longitude = EXCLUDED.longitude, reminder_minutes = EXCLUDED.reminder_minutes
            WHERE events.user_id = EXCLUDED.user_id AND events.deleted_at IS NULL
            RETURNING \(unescaped: Self.columns)
            """, logger: logger)
        for try await row in rows.decode(Row.self) { return Self.event(from: row) }
        // Existe pero es de otro usuario o fue eliminado en otro dispositivo.
        throw HTTPError(.conflict, message: "El evento fue eliminado o no está disponible")
    }

    @Sendable func setCompletion(_ request: Request, context: AppRequestContext) async throws -> CalendarEvent {
        let userID = try context.requireUser()
        let id = try Self.id(context)
        let input = try await request.decode(as: CompletionUpdate.self, context: context)
        let rows = try await database.query("""
            UPDATE events
            SET is_completed = \(input.isCompleted),
                completed_at = CASE WHEN \(input.isCompleted) THEN COALESCE(completed_at, now()) ELSE NULL END
            WHERE id = \(id) AND user_id = \(userID) AND deleted_at IS NULL
            RETURNING \(unescaped: Self.columns)
            """, logger: logger)
        for try await row in rows.decode(Row.self) { return Self.event(from: row) }
        throw HTTPError(.notFound)
    }

    @Sendable func delete(_ request: Request, context: AppRequestContext) async throws -> Response {
        let userID = try context.requireUser()
        let id = try Self.id(context)
        try await database.query("""
            UPDATE events SET deleted_at = now()
            WHERE id = \(id) AND user_id = \(userID) AND deleted_at IS NULL
            """, logger: logger)
        return Response(status: .noContent)  // idempotente
    }

    // MARK: - Utilidades

    private static func id(_ context: AppRequestContext) throws -> UUID {
        guard let raw = context.parameters.get("id"), let id = UUID(uuidString: raw) else {
            throw HTTPError(.badRequest, message: "id inválido")
        }
        return id
    }

    private static func date(_ request: Request, _ name: String) -> Date? {
        request.uri.queryParameters.get(name).flatMap { try? Date.ISO8601FormatStyle().parse($0) }
    }

    private static func event(from row: Row) -> CalendarEvent {
        let (id, title, notes, kind, start, end, due, done, doneAt, place, lat, lon, reminder, updated) = row
        var location: EventLocation?
        if let place, let lat, let lon { location = EventLocation(name: place, latitude: lat, longitude: lon) }
        return CalendarEvent(id: id, title: title, notes: notes, kind: EventKind(rawValue: kind) ?? .personal,
                             start: start, end: end, dueDate: due, isCompleted: done, completedAt: doneAt,
                             location: location, reminderMinutes: reminder.map(Int.init), updatedAt: updated)
    }
}
