import Foundation

/// Tipo de actividad. El `rawValue` es el valor que se guarda en Postgres (`events.kind`).
public enum EventKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case lecture = "class"
    case work
    case study
    case gym
    case task
    case project
    case personal

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .lecture: "Clase"
        case .work: "Trabajo"
        case .study: "Estudio"
        case .gym: "Gym"
        case .task: "Tarea"
        case .project: "Proyecto"
        case .personal: "Personal"
        }
    }

    /// Nombre de SF Symbol usado en toda la app.
    public var symbolName: String {
        switch self {
        case .lecture: "book.closed.fill"
        case .work: "laptopcomputer"
        case .study: "book.fill"
        case .gym: "dumbbell.fill"
        case .task: "calendar.badge.clock"
        case .project: "folder.fill"
        case .personal: "person.fill"
        }
    }
}

public struct EventLocation: Codable, Hashable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, latitude: Double, longitude: Double) {
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }
}

/// Actividad del calendario. El `id` lo genera el cliente para poder crear
/// eventos sin conexión y sincronizarlos después (upsert idempotente).
public struct CalendarEvent: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var notes: String
    public var kind: EventKind
    public var start: Date
    public var end: Date
    /// Fecha de entrega (tareas, proyectos). Si existe, es la fecha "relevante".
    public var dueDate: Date?
    public var isCompleted: Bool
    public var completedAt: Date?
    public var location: EventLocation?
    /// Minutos antes del inicio (o de la entrega) para notificar. `nil` = sin aviso.
    public var reminderMinutes: Int?
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        kind: EventKind,
        start: Date,
        end: Date,
        dueDate: Date? = nil,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        location: EventLocation? = nil,
        reminderMinutes: Int? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.kind = kind
        self.start = start
        self.end = end
        self.dueDate = dueDate
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.location = location
        self.reminderMinutes = reminderMinutes
        self.updatedAt = updatedAt
    }

    /// Fecha que importa para "próximos eventos" y avisos: la entrega si existe, si no el inicio.
    public var relevantDate: Date { dueDate ?? start }

    public var durationMinutes: Int { max(0, Int(end.timeIntervalSince(start) / 60)) }

    /// Momento en que debe sonar el recordatorio, si tiene uno.
    public var reminderDate: Date? {
        reminderMinutes.map { relevantDate.addingTimeInterval(TimeInterval(-$0 * 60)) }
    }

    public func isOverdue(now: Date) -> Bool {
        guard !isCompleted, let dueDate else { return false }
        return dueDate < now
    }
}

// MARK: - Validación (compartida por app y servidor)

public enum EventValidationError: Error, Equatable, Sendable, CustomStringConvertible {
    case emptyTitle
    case titleTooLong
    case endBeforeStart
    case invalidReminder
    case invalidLocation

    public var description: String {
        switch self {
        case .emptyTitle: "El título no puede estar vacío."
        case .titleTooLong: "El título no puede superar 200 caracteres."
        case .endBeforeStart: "La hora de fin debe ser posterior a la de inicio."
        case .invalidReminder: "El recordatorio debe estar entre 0 minutos y 7 días."
        case .invalidLocation: "La ubicación no es válida."
        }
    }
}

extension CalendarEvent {
    public static let maxTitleLength = 200
    public static let maxReminderMinutes = 7 * 24 * 60

    public func validate() throws(EventValidationError) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { throw .emptyTitle }
        if trimmed.count > Self.maxTitleLength { throw .titleTooLong }
        if end <= start { throw .endBeforeStart }
        if let reminderMinutes, !(0...Self.maxReminderMinutes).contains(reminderMinutes) { throw .invalidReminder }
        if let location, !(-90...90).contains(location.latitude) || !(-180...180).contains(location.longitude) {
            throw .invalidLocation
        }
    }
}
