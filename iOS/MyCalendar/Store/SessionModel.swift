import CalendarCore
import Foundation
import Observation

/// Estado de autenticación. El token vive en el Keychain; el perfil en UserDefaults
/// para poder mostrar la app al instante sin esperar a la red.
@MainActor
@Observable
final class SessionModel {
    enum State: Equatable {
        case loading
        case signedOut
        case local
        case signedIn(UserProfile)
    }

    private(set) var state: State = .loading
    private(set) var isWorking = false
    var errorMessage: String?

    let baseURL: URL
    let microsoftClientID: String
    @ObservationIgnored private var token: String?

    private static let tokenAccount = "session-token"
    private static let profileKey = "session-profile"
    private static let localModeKey = "local-mode"

    init(bundle: Bundle = .main) {
        let configuredURL = (bundle.object(forInfoDictionaryKey: "APIBaseURL") as? String).flatMap(URL.init(string:))
        baseURL = configuredURL ?? URL(string: "http://localhost:8080")!
        microsoftClientID = bundle.object(forInfoDictionaryKey: "MicrosoftClientID") as? String ?? ""
        restore()
    }

    var api: APIClient? {
        token.map { APIClient(baseURL: baseURL, token: $0) }
    }

    var owner: DataOwner? {
        switch state {
        case .local: .local
        case .signedIn(let profile): .user(profile.id)
        case .loading, .signedOut: nil
        }
    }

    var profile: UserProfile? {
        if case .signedIn(let profile) = state { return profile }
        return nil
    }

    private func restore() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Self.localModeKey) {
            state = .local
        } else if let token = Keychain.get(Self.tokenAccount),
                  let data = defaults.data(forKey: Self.profileKey),
                  let profile = try? JSONDecoder().decode(UserProfile.self, from: data) {
            self.token = token
            state = .signedIn(profile)
        } else {
            state = .signedOut
        }
    }

    // MARK: Acciones

    func signInWithApple(idToken: String, nonce: String, displayName: String?) async {
        await authenticate(AuthRequest(provider: .apple, idToken: idToken, nonce: nonce, displayName: displayName))
    }

    func signInWithMicrosoft() async {
        guard !microsoftClientID.isEmpty, !microsoftClientID.hasPrefix("00000000") else {
            errorMessage = "Falta configurar MICROSOFT_CLIENT_ID en iOS/Config/Shared.xcconfig."
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            let signer = MicrosoftSignIn(clientID: microsoftClientID, bundleID: Bundle.main.bundleIdentifier ?? "")
            let result = try await signer.signIn()
            await authenticate(AuthRequest(provider: .microsoft, idToken: result.idToken, nonce: result.nonce))
        } catch MicrosoftSignIn.Failure.cancelled {
            // El usuario cerró la hoja: no es un error.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func useLocalMode() {
        UserDefaults.standard.set(true, forKey: Self.localModeKey)
        errorMessage = nil
        state = .local
    }

    func signOut() async {
        if let api { try? await api.logout() }
        clearCredentials()
    }

    /// El servidor rechazó el token (expiró o fue revocado).
    func sessionExpired() {
        clearCredentials()
        errorMessage = APIError.unauthorized.errorDescription
    }

    private func authenticate(_ request: AuthRequest) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let response = try await APIClient(baseURL: baseURL, token: nil).login(request)
            Keychain.set(response.token, for: Self.tokenAccount)
            UserDefaults.standard.set(try? JSONEncoder().encode(response.user), forKey: Self.profileKey)
            UserDefaults.standard.set(false, forKey: Self.localModeKey)
            token = response.token
            state = .signedIn(response.user)
        } catch let error as APIError {
            errorMessage = error == .unauthorized ? "No se pudo verificar tu cuenta." : error.errorDescription
        } catch {
            errorMessage = "No se pudo iniciar sesión."
        }
    }

    private func clearCredentials() {
        Keychain.remove(Self.tokenAccount)
        UserDefaults.standard.removeObject(forKey: Self.profileKey)
        UserDefaults.standard.set(false, forKey: Self.localModeKey)
        token = nil
        state = .signedOut
    }
}
