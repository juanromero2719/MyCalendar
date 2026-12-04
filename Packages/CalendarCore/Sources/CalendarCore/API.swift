import Foundation

// Contrato JSON entre la app y el servidor. Al vivir en el núcleo compartido,
// un cambio aquí rompe la compilación de ambos lados en vez de fallar en producción.
// Las fechas viajan en ISO 8601 (`JSONEncoder.DateEncodingStrategy.iso8601`).

public enum AuthProvider: String, Codable, Sendable, CaseIterable {
    case apple
    case microsoft

    public var displayName: String {
        switch self {
        case .apple: "Apple"
        case .microsoft: "Microsoft"
        }
    }
}

/// POST /auth/login
public struct AuthRequest: Codable, Sendable {
    public var provider: AuthProvider
    /// id_token (JWT) emitido por Apple o Microsoft. El servidor verifica firma, emisor, audiencia y vigencia.
    public var idToken: String
    /// Nonce original (sin hash). Protege contra la reutilización de tokens robados.
    public var nonce: String
    /// Apple solo envía el nombre en el primer inicio de sesión.
    public var displayName: String?

    public init(provider: AuthProvider, idToken: String, nonce: String, displayName: String? = nil) {
        self.provider = provider
        self.idToken = idToken
        self.nonce = nonce
        self.displayName = displayName
    }
}

public struct UserProfile: Codable, Sendable, Hashable {
    public var id: UUID
    public var displayName: String?
    public var email: String?
    public var provider: AuthProvider

    public init(id: UUID, displayName: String?, email: String?, provider: AuthProvider) {
        self.id = id
        self.displayName = displayName
        self.email = email
        self.provider = provider
    }
}

public struct AuthResponse: Codable, Sendable {
    /// Token de sesión opaco. Se envía como `Authorization: Bearer <token>`.
    public var token: String
    public var expiresAt: Date
    public var user: UserProfile

    public init(token: String, expiresAt: Date, user: UserProfile) {
        self.token = token
        self.expiresAt = expiresAt
        self.user = user
    }
}

public enum ThemeKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case standard = "default"
    case pink

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .standard: "Default"
        case .pink: "Pink"
        }
    }
}

/// GET/PUT /api/settings
public struct UserSettings: Codable, Sendable, Hashable {
    public var theme: ThemeKind
    public var dayStartHour: Int
    public var dayEndHour: Int
    public var defaultReminderMinutes: Int?
    public var notificationsEnabled: Bool

    public init(theme: ThemeKind = .standard, dayStartHour: Int = 7, dayEndHour: Int = 21,
                defaultReminderMinutes: Int? = 15, notificationsEnabled: Bool = true) {
        self.theme = theme
        self.dayStartHour = dayStartHour
        self.dayEndHour = dayEndHour
        self.defaultReminderMinutes = defaultReminderMinutes
        self.notificationsEnabled = notificationsEnabled
    }

    public static let `default` = UserSettings()

    public var isValid: Bool {
        (0...23).contains(dayStartHour) && (1...24).contains(dayEndHour) && dayEndHour > dayStartHour
            && (defaultReminderMinutes.map { (0...CalendarEvent.maxReminderMinutes).contains($0) } ?? true)
    }
}

/// GET /api/events/changes?since=… — sincronización incremental.
public struct EventChanges: Codable, Sendable {
    public var events: [CalendarEvent]
    public var deletedIDs: [UUID]
    /// Hora del servidor al responder; el cliente la usa como próximo `since`.
    public var serverTime: Date

    public init(events: [CalendarEvent], deletedIDs: [UUID], serverTime: Date) {
        self.events = events
        self.deletedIDs = deletedIDs
        self.serverTime = serverTime
    }
}

/// PATCH /api/events/{id}/completion
public struct CompletionUpdate: Codable, Sendable {
    public var isCompleted: Bool
    public init(isCompleted: Bool) { self.isCompleted = isCompleted }
}

/// Cuerpo de error del servidor.
public struct APIErrorBody: Codable, Sendable {
    public var error: String
    public init(error: String) { self.error = error }
}
