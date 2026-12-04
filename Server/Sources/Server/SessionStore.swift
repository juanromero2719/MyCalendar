import CalendarCore
import Crypto
import Foundation
import Hummingbird
import Logging
import PostgresNIO

/// Tokens de sesión opacos (32 bytes aleatorios). En la base solo se guarda su SHA-256,
/// y las sesiones válidas se cachean 60 s en memoria para no consultar Postgres en cada petición.
actor SessionStore {
    private let client: PostgresClient
    private let lifetimeDays: Int
    private let logger: Logger
    private var cache: [String: (userID: UUID, provider: AuthProvider, validUntil: Date)] = [:]
    private static let cacheSeconds: TimeInterval = 60
    private static let maxCacheEntries = 10_000

    init(client: PostgresClient, lifetimeDays: Int, logger: Logger) {
        self.client = client
        self.lifetimeDays = lifetimeDays
        self.logger = logger
    }

    static func hash(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func create(userID: UUID, provider: AuthProvider) async throws -> (token: String, expiresAt: Date) {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        let token = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let expiresAt = Date().addingTimeInterval(TimeInterval(lifetimeDays * 86_400))
        let tokenHash = Self.hash(token)
        let providerName = provider.rawValue
        try await client.query("""
            INSERT INTO sessions (token_hash, user_id, provider, expires_at)
            VALUES (\(tokenHash), \(userID), \(providerName), \(expiresAt))
            """, logger: logger)
        return (token, expiresAt)
    }

    func validate(_ token: String) async throws -> (userID: UUID, provider: AuthProvider)? {
        let tokenHash = Self.hash(token)
        let now = Date()
        if let hit = cache[tokenHash], hit.validUntil > now {
            return (hit.userID, hit.provider)
        }
        let rows = try await client.query("""
            SELECT user_id, provider, expires_at FROM sessions
            WHERE token_hash = \(tokenHash) AND expires_at > now()
            """, logger: logger)
        for try await (userID, providerName, expiresAt) in rows.decode((UUID, String, Date).self) {
            guard let provider = AuthProvider(rawValue: providerName) else { return nil }
            if cache.count >= Self.maxCacheEntries { cache.removeAll(keepingCapacity: true) }
            cache[tokenHash] = (userID, provider, min(expiresAt, now.addingTimeInterval(Self.cacheSeconds)))
            return (userID, provider)
        }
        return nil
    }

    func revoke(_ token: String) async throws {
        let tokenHash = Self.hash(token)
        cache[tokenHash] = nil
        try await client.query("DELETE FROM sessions WHERE token_hash = \(tokenHash)", logger: logger)
    }
}

/// Exige `Authorization: Bearer <token>` válido y deja el usuario en el contexto.
struct AuthMiddleware: RouterMiddleware {
    typealias Context = AppRequestContext
    let sessions: SessionStore

    func handle(_ request: Request, context: Context,
                next: (Request, Context) async throws -> Response) async throws -> Response {
        guard let token = Self.bearerToken(request),
              let session = try await sessions.validate(token)
        else { throw HTTPError(.unauthorized, message: "Sesión inválida o expirada") }
        var context = context
        context.userID = session.userID
        context.provider = session.provider
        return try await next(request, context)
    }

    static func bearerToken(_ request: Request) -> String? {
        guard let header = request.headers[.authorization], header.hasPrefix("Bearer ") else { return nil }
        let token = header.dropFirst(7).trimmingCharacters(in: .whitespaces)
        return token.isEmpty ? nil : token
    }
}
