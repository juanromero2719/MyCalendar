import CalendarCore
import Foundation

enum APIError: Error, Equatable, LocalizedError {
    case unauthorized
    case conflict
    case notFound
    case offline
    case invalidResponse
    case server(String)

    var errorDescription: String? {
        switch self {
        case .unauthorized: "Tu sesión expiró. Vuelve a iniciar sesión."
        case .conflict: "La actividad fue eliminada en otro dispositivo."
        case .notFound: "No se encontró el recurso."
        case .offline: "No hay conexión con el servidor."
        case .invalidResponse: "Respuesta inesperada del servidor."
        case .server(let message): message
        }
    }
}

/// Cliente HTTP mínimo sobre URLSession. Es un valor inmutable y `Sendable`:
/// se puede usar desde cualquier tarea sin sincronización.
struct APIClient: Sendable {
    let baseURL: URL
    let token: String?

    // MARK: Autenticación

    func login(_ request: AuthRequest) async throws -> AuthResponse {
        try await send("POST", "auth/login", body: Self.encode(request))
    }

    func logout() async throws {
        _ = try await data("POST", "auth/logout")
    }

    // MARK: Actividades

    func changes(since: Date?) async throws -> EventChanges {
        let query = since.map { [URLQueryItem(name: "since", value: $0.formatted(.iso8601))] } ?? []
        return try await send("GET", "api/events/changes", query: query)
    }

    func upsert(_ event: CalendarEvent) async throws -> CalendarEvent {
        try await send("PUT", "api/events/\(event.id.uuidString)", body: Self.encode(event))
    }

    func deleteEvent(_ id: UUID) async throws {
        do {
            _ = try await data("DELETE", "api/events/\(id.uuidString)")
        } catch APIError.notFound {
            // Ya no existe: el objetivo se cumplió.
        }
    }

    // MARK: Configuración

    func settings() async throws -> UserSettings {
        try await send("GET", "api/settings")
    }

    func saveSettings(_ settings: UserSettings) async throws -> UserSettings {
        try await send("PUT", "api/settings", body: Self.encode(settings))
    }

    // MARK: Transporte

    private func send<Response: Decodable>(_ method: String, _ path: String,
                                           query: [URLQueryItem] = [], body: Data? = nil) async throws -> Response {
        let payload = try await data(method, path, query: query, body: body)
        do {
            return try Self.decoder().decode(Response.self, from: payload)
        } catch {
            throw APIError.invalidResponse
        }
    }

    private func data(_ method: String, _ path: String,
                      query: [URLQueryItem] = [], body: Data? = nil) async throws -> Data {
        guard var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        else { throw APIError.invalidResponse }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.invalidResponse }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIError.offline
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        switch http.statusCode {
        case 200..<300: return data
        case 401: throw APIError.unauthorized
        case 404: throw APIError.notFound
        case 409, 410: throw APIError.conflict
        default:
            let message = (try? JSONDecoder().decode(APIErrorBody.self, from: data))?.error
            throw APIError.server(message ?? "Error del servidor (\(http.statusCode))")
        }
    }

    private static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
