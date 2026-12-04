import Hummingbird
import Logging
import PostgresNIO

@main
struct ServerMain {
    static func main() async throws {
        let config = try AppConfig.fromEnvironment()
        var logger = Logger(label: "mycalendar")
        logger.logLevel = config.logLevel

        let database = PostgresClient(configuration: config.postgres, backgroundLogger: logger)
        let migrator = Migrator(client: database, directory: config.migrationsDirectory, logger: logger)

        // `Server migrate`: aplica migraciones pendientes y termina.
        if CommandLine.arguments.dropFirst().first == "migrate" {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask { await database.run() }
                try await migrator.migrate()
                group.cancelAll()
            }
            return
        }

        let identity = IdentityVerifier(appleAudience: config.appleBundleID,
                                        microsoftAudience: config.microsoftClientID,
                                        logger: logger)
        let sessions = SessionStore(client: database, lifetimeDays: config.sessionLifetimeDays, logger: logger)
        let router = buildRouter(database: database, identity: identity, sessions: sessions, logger: logger)

        var app = Application(
            router: router,
            configuration: .init(address: .hostname(config.host, port: config.port), serverName: "MyCalendar"),
            services: [database],
            logger: logger
        )
        app.beforeServerStarts {
            try await migrator.migrate()
        }
        try await app.runService()
    }
}

func buildRouter(database: PostgresClient, identity: IdentityVerifier, sessions: SessionStore,
                 logger: Logger) -> Router<AppRequestContext> {
    let router = Router(context: AppRequestContext.self)
    router.add(middleware: ErrorMiddleware())
    router.get("health") { _, _ in "ok" }

    let auth = AuthController(database: database, identity: identity, sessions: sessions, logger: logger)
    auth.addRoutes(to: router.group("auth"), sessions: sessions)

    let api = router.group("api").add(middleware: AuthMiddleware(sessions: sessions))
    auth.addProfileRoutes(to: api)
    EventController(database: database, logger: logger).addRoutes(to: api.group("events"))
    SettingsController(database: database, logger: logger).addRoutes(to: api.group("settings"))
    return router
}
