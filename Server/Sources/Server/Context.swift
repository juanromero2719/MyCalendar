import CalendarCore
import Foundation
import Hummingbird

/// Contexto por petición: lleva el usuario autenticado y usa fechas ISO 8601,
/// igual que la app (contrato definido en CalendarCore).
struct AppRequestContext: RequestContext {
    var coreContext: CoreRequestContextStorage
    var userID: UUID?
    var provider: AuthProvider?

    init(source: ApplicationRequestContextSource) {
        self.coreContext = .init(source: source)
    }

    var requestDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    var responseEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    /// Usuario autenticado; el `AuthMiddleware` garantiza que existe en `/api/*`.
    func requireUser() throws -> UUID {
        guard let userID else { throw HTTPError(.unauthorized) }
        return userID
    }
}

// El contrato vive en CalendarCore; aquí solo se declara que Hummingbird puede responder con él.
extension AuthResponse: @retroactive ResponseEncodable {}
extension UserProfile: @retroactive ResponseEncodable {}
extension UserSettings: @retroactive ResponseEncodable {}
extension CalendarEvent: @retroactive ResponseEncodable {}
extension EventChanges: @retroactive ResponseEncodable {}

/// Convierte errores en JSON `{"error": "..."}` con el código HTTP adecuado.
struct ErrorMiddleware: RouterMiddleware {
    typealias Context = AppRequestContext

    func handle(_ request: Request, context: Context,
                next: (Request, Context) async throws -> Response) async throws -> Response {
        do {
            return try await next(request, context)
        } catch let error as HTTPError {
            return Self.json(status: error.status, message: error.body ?? error.status.reasonPhrase)
        } catch let error as EventValidationError {
            return Self.json(status: .unprocessableContent, message: error.description)
        } catch is DecodingError {
            return Self.json(status: .badRequest, message: "JSON inválido")
        } catch {
            context.logger.error("Error no controlado: \(String(reflecting: error))")
            return Self.json(status: .internalServerError, message: "Error interno")
        }
    }

    static func json(status: HTTPResponse.Status, message: String) -> Response {
        let body = (try? JSONEncoder().encode(APIErrorBody(error: message))) ?? Data()
        return Response(status: status,
                        headers: [.contentType: "application/json; charset=utf-8"],
                        body: .init(byteBuffer: ByteBuffer(bytes: body)))
    }
}
