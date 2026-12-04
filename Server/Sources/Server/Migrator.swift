import Foundation
import Logging
import PostgresNIO

/// Aplica los archivos de `migrations/` en orden (`AAAAMMDD_NNN_descripcion.sql`).
/// Cada archivo se divide en sentencias y se ejecuta dentro de una transacción junto
/// con su registro en `schema_migrations`: o se aplica completo o no se aplica nada.
struct Migrator {
    let client: PostgresClient
    let directory: String
    let logger: Logger

    struct Migration: Comparable {
        let version: String      // 20261204_001
        let description: String  // crear_funcion_updated_at
        let url: URL
        static func < (a: Migration, b: Migration) -> Bool { a.version < b.version }
    }

    enum MigrationError: Error, CustomStringConvertible {
        case invalidName(String)
        case duplicateVersion(String)
        case unsafeContent(String)

        var description: String {
            switch self {
            case .invalidName(let n): "Nombre de migración inválido: \(n). Formato: AAAAMMDD_NNN_descripcion.sql"
            case .duplicateVersion(let v): "Versión de migración duplicada: \(v)"
            case .unsafeContent(let n): "\(n) no debe contener BEGIN/COMMIT: el migrador ya usa una transacción"
            }
        }
    }

    /// Lee y valida los archivos, ordenados por versión.
    static func discover(in directory: String) throws -> [Migration] {
        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".sql") }
        var seen = Set<String>()
        var result: [Migration] = []
        for name in names {
            let base = String(name.dropLast(4))
            let parts = base.split(separator: "_", maxSplits: 2).map(String.init)
            guard parts.count == 3, parts[0].count == 8, parts[0].allSatisfy(\.isNumber),
                  parts[1].count == 3, parts[1].allSatisfy(\.isNumber),
                  !parts[2].isEmpty, parts[2].allSatisfy({ $0.isLowercase || $0.isNumber || $0 == "_" })
            else { throw MigrationError.invalidName(name) }
            let version = "\(parts[0])_\(parts[1])"
            guard seen.insert(version).inserted else { throw MigrationError.duplicateVersion(version) }
            result.append(Migration(version: version, description: parts[2], url: folder.appendingPathComponent(name)))
        }
        return result.sorted()
    }

    func migrate() async throws {
        try await client.query("""
            CREATE TABLE IF NOT EXISTS schema_migrations (
                version     text PRIMARY KEY,
                description text NOT NULL,
                applied_at  timestamptz NOT NULL DEFAULT now()
            )
            """, logger: logger)

        var applied = Set<String>()
        for try await version in try await client.query("SELECT version FROM schema_migrations", logger: logger)
            .decode(String.self) {
            applied.insert(version)
        }

        let pending = try Self.discover(in: directory).filter { !applied.contains($0.version) }
        guard !pending.isEmpty else {
            logger.info("Migraciones al día (\(applied.count) aplicadas)")
            return
        }

        for migration in pending {
            let sql = try String(contentsOf: migration.url, encoding: .utf8)
            let upper = sql.uppercased()
            if upper.range(of: #"(^|\n)\s*(BEGIN|COMMIT)\s*;"#, options: .regularExpression) != nil {
                throw MigrationError.unsafeContent(migration.url.lastPathComponent)
            }
            let statements = SQLSplitter.statements(in: sql)
            let version = migration.version
            let description = migration.description

            // Una conexión, una transacción: o se aplica el archivo completo o nada.
            try await client.withConnection { connection in
                try await connection.query("BEGIN", logger: logger)
                do {
                    for statement in statements {
                        try await connection.query(PostgresQuery(unsafeSQL: statement), logger: logger)
                    }
                    try await connection.query(
                        "INSERT INTO schema_migrations (version, description) VALUES (\(version), \(description))",
                        logger: logger)
                    try await connection.query("COMMIT", logger: logger)
                } catch {
                    _ = try? await connection.query("ROLLBACK", logger: logger)
                    logger.error("Falló la migración \(version): \(String(reflecting: error))")
                    throw error
                }
            }
            logger.info("Migración aplicada: \(version) \(description) (\(statements.count) sentencias)")
        }
    }
}

/// Divide un script SQL en sentencias por `;`, ignorando los `;` dentro de cadenas
/// ('…', "…"), comentarios (-- y /* */) y cuerpos con comillas de dólar ($$…$$, $tag$…$tag$).
/// Necesario porque el protocolo extendido de Postgres ejecuta una sentencia por consulta.
enum SQLSplitter {
    static func statements(in sql: String) -> [String] {
        let chars = Array(sql)
        var statements: [String] = []
        var current = ""
        var i = 0

        func flush() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { statements.append(trimmed) }
            current = ""
        }

        func peek(_ offset: Int) -> Character? {
            i + offset < chars.count ? chars[i + offset] : nil
        }

        while i < chars.count {
            let c = chars[i]

            if c == "-", peek(1) == "-" {                       // comentario de línea
                while i < chars.count, chars[i] != "\n" { i += 1 }
                continue
            }
            if c == "/", peek(1) == "*" {                       // comentario de bloque
                i += 2
                while i < chars.count, !(chars[i] == "*" && peek(1) == "/") { i += 1 }
                i += 2
                continue
            }
            if c == "'" || c == "\"" {                          // cadena o identificador
                current.append(c)
                i += 1
                while i < chars.count {
                    current.append(chars[i])
                    if chars[i] == c { i += 1; break }
                    i += 1
                }
                continue
            }
            if c == "$", let tag = dollarTag(chars, at: i) {    // $$ … $$ o $tag$ … $tag$
                current.append(contentsOf: tag)
                i += tag.count
                let tagChars = Array(tag)
                while i < chars.count {
                    if chars[i] == "$", i + tagChars.count <= chars.count,
                       Array(chars[i..<(i + tagChars.count)]) == tagChars {
                        current.append(contentsOf: tag)
                        i += tagChars.count
                        break
                    }
                    current.append(chars[i])
                    i += 1
                }
                continue
            }
            if c == ";" {
                flush()
                i += 1
                continue
            }
            current.append(c)
            i += 1
        }
        flush()
        return statements
    }

    /// Devuelve `$tag$` si en `index` empieza una comilla de dólar válida.
    private static func dollarTag(_ chars: [Character], at index: Int) -> String? {
        var j = index + 1
        var name = ""
        while j < chars.count, chars[j] != "$" {
            let ch = chars[j]
            guard ch == "_" || ch.isLetter || (ch.isNumber && !name.isEmpty) else { return nil }
            name.append(ch)
            j += 1
        }
        guard j < chars.count else { return nil }
        return "$\(name)$"
    }
}
