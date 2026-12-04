import AuthenticationServices
import Foundation
import UIKit

/// Inicio de sesión con cuenta Microsoft (personal, trabajo o escuela) usando
/// OAuth 2.0 + PKCE en una hoja segura del sistema. Sin dependencias (no MSAL):
/// solo necesitamos el id_token, que luego verifica nuestro servidor.
///
/// Registro en portal.azure.com → Microsoft Entra ID → App registrations:
/// - Supported account types: "Accounts in any organizational directory and personal Microsoft accounts"
/// - Platform: "Mobile and desktop applications", redirect URI `msauth.<bundle id>://auth`
@MainActor
final class MicrosoftSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    struct Result: Sendable {
        let idToken: String
        let nonce: String
    }

    enum Failure: LocalizedError {
        case cancelled
        case provider(String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .cancelled: "Inicio de sesión cancelado."
            case .provider(let message): message
            case .invalidResponse: "Microsoft devolvió una respuesta inválida."
            }
        }
    }

    private let clientID: String
    private let callbackScheme: String
    private var session: ASWebAuthenticationSession?

    private static let authority = "https://login.microsoftonline.com/common/oauth2/v2.0"
    private static let scope = "openid profile email"

    init(clientID: String, bundleID: String) {
        self.clientID = clientID
        self.callbackScheme = "msauth.\(bundleID)"
    }

    private var redirectURI: String { "\(callbackScheme)://auth" }

    func signIn() async throws -> Result {
        let verifier = Nonce.random(length: 64)
        let state = Nonce.random(length: 24)
        let nonce = Nonce.random(length: 32)

        var components = URLComponents(string: "\(Self.authority)/authorize")!
        components.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "response_mode", value: "query"),
            .init(name: "scope", value: Self.scope),
            .init(name: "code_challenge", value: Nonce.sha256Base64URL(verifier)),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "nonce", value: nonce),
            .init(name: "prompt", value: "select_account"),
        ]
        guard let authorizeURL = components.url else { throw Failure.invalidResponse }

        let callback = try await present(authorizeURL)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if let error = value("error") {
            if error == "access_denied" { throw Failure.cancelled }
            throw Failure.provider(value("error_description") ?? error)
        }
        guard value("state") == state, let code = value("code") else { throw Failure.invalidResponse }

        let idToken = try await exchange(code: code, verifier: verifier)
        return Result(idToken: idToken, nonce: nonce)
    }

    private func present(_ url: URL) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { @Sendable callbackURL, error in
                if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    continuation.resume(throwing: Failure.cancelled)
                } else {
                    continuation.resume(throwing: Failure.provider(error?.localizedDescription ?? "Error desconocido"))
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            self.session = session
            if !session.start() {
                continuation.resume(throwing: Failure.invalidResponse)
            }
        }
    }

    private struct TokenResponse: Decodable {
        let id_token: String?
        let error: String?
        let error_description: String?
    }

    private func exchange(code: String, verifier: String) async throws -> String {
        var request = URLRequest(url: URL(string: "\(Self.authority)/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let form = [
            "client_id": clientID,
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "code_verifier": verifier,
            "scope": Self.scope,
        ]
        request.httpBody = Data(form.map { "\($0.key)=\(Self.formEncode($0.value))" }.joined(separator: "&").utf8)

        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(TokenResponse.self, from: data)
        guard let idToken = response.id_token else {
            throw Failure.provider(response.error_description ?? response.error ?? "Sin id_token")
        }
        return idToken
    }

    private static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
                .first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }
}
