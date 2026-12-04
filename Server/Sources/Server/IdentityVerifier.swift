import AsyncHTTPClient
import CalendarCore
import Crypto
import Foundation
import JWTKit
import Logging
import NIOCore

/// Claims OIDC que usamos de los id_tokens de Apple y Microsoft.
struct IdentityTokenPayload: JWTPayload {
    let iss: IssuerClaim
    let sub: SubjectClaim
    let aud: AudienceClaim
    let exp: ExpirationClaim
    let email: String?
    let name: String?
    let preferred_username: String?
    /// Microsoft: id del tenant (determina el emisor esperado).
    let tid: String?
    let nonce: String?

    func verify(using algorithm: some JWTAlgorithm) throws {
        try exp.verifyNotExpired()
    }
}

struct VerifiedIdentity: Sendable {
    let provider: AuthProvider
    let subject: String
    let email: String?
    let name: String?
}

/// Verifica id_tokens: firma con las claves públicas (JWKS) del proveedor, emisor,
/// audiencia (nuestro bundle id / client id), vigencia y nonce.
/// Las JWKS se guardan en memoria 1 h para no pedirlas en cada inicio de sesión.
actor IdentityVerifier {
    private let appleAudience: String
    private let microsoftAudience: String
    private let logger: Logger
    private var cache: [AuthProvider: (keys: JWTKeyCollection, fetchedAt: Date)] = [:]

    private static let jwksURL: [AuthProvider: String] = [
        .apple: "https://appleid.apple.com/auth/keys",
        .microsoft: "https://login.microsoftonline.com/common/discovery/v2.0/keys",
    ]

    init(appleAudience: String, microsoftAudience: String, logger: Logger) {
        self.appleAudience = appleAudience
        self.microsoftAudience = microsoftAudience
        self.logger = logger
    }

    enum VerificationError: Error {
        case wrongIssuer, wrongNonce, jwksUnavailable
    }

    func verify(_ request: AuthRequest) async throws -> VerifiedIdentity {
        let keys = try await keys(for: request.provider)
        let payload: IdentityTokenPayload
        do {
            payload = try await keys.verify(request.idToken, as: IdentityTokenPayload.self)
        } catch {
            // Las claves rotan: si la firma no cuadra, se recargan una vez.
            cache[request.provider] = nil
            payload = try await self.keys(for: request.provider).verify(request.idToken, as: IdentityTokenPayload.self)
        }

        switch request.provider {
        case .apple:
            try payload.aud.verifyIntendedAudience(includes: appleAudience)
            guard payload.iss.value == "https://appleid.apple.com" else { throw VerificationError.wrongIssuer }
            // Apple devuelve en el token el SHA-256 (hex) del nonce que envió la app.
            let expected = SHA256.hash(data: Data(request.nonce.utf8)).map { String(format: "%02x", $0) }.joined()
            guard payload.nonce == expected else { throw VerificationError.wrongNonce }
        case .microsoft:
            try payload.aud.verifyIntendedAudience(includes: microsoftAudience)
            guard let tid = payload.tid, payload.iss.value == "https://login.microsoftonline.com/\(tid)/v2.0"
            else { throw VerificationError.wrongIssuer }
            guard payload.nonce == request.nonce else { throw VerificationError.wrongNonce }
        }

        return VerifiedIdentity(provider: request.provider, subject: payload.sub.value,
                                email: payload.email ?? payload.preferred_username,
                                name: payload.name)
    }

    private func keys(for provider: AuthProvider) async throws -> JWTKeyCollection {
        if let cached = cache[provider], Date().timeIntervalSince(cached.fetchedAt) < 3600 {
            return cached.keys
        }
        guard let url = Self.jwksURL[provider] else { throw VerificationError.jwksUnavailable }
        let response = try await HTTPClient.shared.execute(HTTPClientRequest(url: url), timeout: .seconds(10))
        guard response.status == .ok else { throw VerificationError.jwksUnavailable }
        let body = try await response.body.collect(upTo: 1 << 20)
        let jwks = try JSONDecoder().decode(JWKS.self, from: Data(buffer: body))
        let keys = JWTKeyCollection()
        try await keys.add(jwks: jwks)
        cache[provider] = (keys, Date())
        logger.info("JWKS de \(provider.rawValue) actualizadas")
        return keys
    }
}
