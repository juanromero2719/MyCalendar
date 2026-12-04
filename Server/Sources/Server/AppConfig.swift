import Foundation
import Logging
import PostgresNIO

/// Configuración leída de variables de entorno (ver `.env.example` en la raíz).
struct AppConfig {
    var host: String
    var port: Int
    var postgres: PostgresClient.Configuration
    var migrationsDirectory: String
    var appleBundleID: String
    var microsoftClientID: String
    var sessionLifetimeDays: Int
    var logLevel: Logger.Level

    struct MissingVariable: Error, CustomStringConvertible {
        let name: String
        var description: String { "Falta la variable de entorno \(name)" }
    }

    static func fromEnvironment(_ env: [String: String] = ProcessInfo.processInfo.environment) throws -> AppConfig {
        func required(_ name: String) throws -> String {
            guard let value = env[name], !value.isEmpty else { throw MissingVariable(name: name) }
            return value
        }

        var postgres = PostgresClient.Configuration(
            host: env["DB_HOST"] ?? "localhost",
            port: Int(env["DB_PORT"] ?? "") ?? 5432,
            username: try required("DB_USER"),
            password: env["DB_PASSWORD"],
            database: env["DB_NAME"] ?? "mycalendar",
            tls: .disable
        )
        postgres.options.maximumConnections = Int(env["DB_MAX_CONNECTIONS"] ?? "") ?? 20

        return AppConfig(
            host: env["HOST"] ?? "0.0.0.0",
            port: Int(env["PORT"] ?? "") ?? 8080,
            postgres: postgres,
            migrationsDirectory: env["MIGRATIONS_DIR"] ?? "migrations",
            appleBundleID: try required("APPLE_BUNDLE_ID"),
            microsoftClientID: try required("MICROSOFT_CLIENT_ID"),
            sessionLifetimeDays: Int(env["SESSION_DAYS"] ?? "") ?? 60,
            logLevel: Logger.Level(rawValue: env["LOG_LEVEL"] ?? "info") ?? .info
        )
    }
}
