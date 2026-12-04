import CalendarCore
import Foundation
import Hummingbird
import Logging
import PostgresNIO

/// POST /auth/login   → verifica el id_token (Apple o Microsoft) y abre una sesión.
/// POST /auth/logout  → revoca el token de sesión actual.
/// GET  /api/me       → perfil del usuario autenticado.
struct AuthController {
    let database: PostgresClient
    let identity: IdentityVerifier
    let sessions: SessionStore
    let logger: Logger

    func addRoutes(to group: RouterGroup<AppRequestContext>, sessions: SessionStore) {
        group.post("login", use: login)
        group.post("logout") { request, _ in
            if let token = AuthMiddleware.bearerToken(request) {
                try await sessions.revoke(token)
            }
            return Response(status: .noContent)
        }
    }

    func addProfileRoutes(to group: RouterGroup<AppRequestContext>) {
        group.get("me", use: me)
    }

    @Sendable func login(_ request: Request, context: AppRequestContext) async throws -> AuthResponse {
        let input = try await request.decode(as: AuthRequest.self, context: context)
        let verified: VerifiedIdentity
        do {
            verified = try await identity.verify(input)
        } catch {
            context.logger.notice("id_token rechazado (\(input.provider.rawValue)): \(String(describing: error))")
            throw HTTPError(.unauthorized, message: "No se pudo verificar la identidad")
        }

        let name = input.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? verified.name
        let user = try await upsertUser(verified, displayName: name)
        let session = try await sessions.create(userID: user.id, provider: verified.provider)
        return AuthResponse(token: session.token, expiresAt: session.expiresAt, user: user)
    }

    @Sendable func me(_ request: Request, context: AppRequestContext) async throws -> UserProfile {
        let userID = try context.requireUser()
        let rows = try await database.query(
            "SELECT display_name, email FROM users WHERE id = \(userID)", logger: logger)
        for try await (name, email) in rows.decode((String?, String?).self) {
            return UserProfile(id: userID, displayName: name, email: email, provider: context.provider ?? .apple)
        }
        throw HTTPError(.notFound)
    }

    /// Busca el usuario por (proveedor, sub) o lo crea, en una sola transacción.
    private func upsertUser(_ identity: VerifiedIdentity, displayName: String?) async throws -> UserProfile {
        let provider = identity.provider.rawValue
        let subject = identity.subject
        let email = identity.email

        return try await database.withConnection { connection in
            try await connection.query("BEGIN", logger: logger)
            do {
                var profile: UserProfile?
                let existing = try await connection.query("""
                    UPDATE users u
                    SET last_login_at = now(),
                        email = COALESCE(u.email, \(email)),
                        display_name = COALESCE(u.display_name, \(displayName))
                    FROM auth_identities i
                    WHERE i.user_id = u.id AND i.provider = \(provider) AND i.subject = \(subject)
                    RETURNING u.id, u.display_name, u.email
                    """, logger: logger)
                for try await (id, name, mail) in existing.decode((UUID, String?, String?).self) {
                    profile = UserProfile(id: id, displayName: name, email: mail, provider: identity.provider)
                }

                if profile == nil {
                    let inserted = try await connection.query("""
                        INSERT INTO users (display_name, email, last_login_at)
                        VALUES (\(displayName), \(email), now())
                        RETURNING id
                        """, logger: logger)
                    for try await id in inserted.decode(UUID.self) {
                        try await connection.query("""
                            INSERT INTO auth_identities (user_id, provider, subject, email)
                            VALUES (\(id), \(provider), \(subject), \(email))
                            """, logger: logger)
                        profile = UserProfile(id: id, displayName: displayName, email: email, provider: identity.provider)
                    }
                }

                try await connection.query("COMMIT", logger: logger)
                guard let profile else { throw HTTPError(.internalServerError) }
                return profile
            } catch {
                _ = try? await connection.query("ROLLBACK", logger: logger)
                throw error
            }
        }
    }
}
