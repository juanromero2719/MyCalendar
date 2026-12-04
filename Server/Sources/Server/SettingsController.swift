import CalendarCore
import Foundation
import Hummingbird
import Logging
import PostgresNIO

/// GET /api/settings → preferencias (o valores por defecto si nunca se guardaron).
/// PUT /api/settings → guarda las preferencias.
struct SettingsController {
    let database: PostgresClient
    let logger: Logger

    func addRoutes(to group: RouterGroup<AppRequestContext>) {
        group.get(use: get)
        group.put(use: put)
    }

    @Sendable func get(_ request: Request, context: AppRequestContext) async throws -> UserSettings {
        let userID = try context.requireUser()
        let rows = try await database.query("""
            SELECT theme, day_start_hour, day_end_hour, default_reminder_minutes, notifications_enabled
            FROM user_settings WHERE user_id = \(userID)
            """, logger: logger)
        for try await (theme, start, end, reminder, notifications) in rows.decode((String, Int32, Int32, Int32?, Bool).self) {
            return UserSettings(theme: ThemeKind(rawValue: theme) ?? .standard,
                                dayStartHour: Int(start), dayEndHour: Int(end),
                                defaultReminderMinutes: reminder.map(Int.init),
                                notificationsEnabled: notifications)
        }
        return .default
    }

    @Sendable func put(_ request: Request, context: AppRequestContext) async throws -> UserSettings {
        let userID = try context.requireUser()
        let settings = try await request.decode(as: UserSettings.self, context: context)
        guard settings.isValid else { throw HTTPError(.unprocessableContent, message: "Configuración inválida") }

        let theme = settings.theme.rawValue
        let start = Int32(settings.dayStartHour)
        let end = Int32(settings.dayEndHour)
        let reminder = settings.defaultReminderMinutes.map(Int32.init)
        try await database.query("""
            INSERT INTO user_settings (user_id, theme, day_start_hour, day_end_hour, default_reminder_minutes, notifications_enabled)
            VALUES (\(userID), \(theme), \(start), \(end), \(reminder), \(settings.notificationsEnabled))
            ON CONFLICT (user_id) DO UPDATE SET
                theme = EXCLUDED.theme, day_start_hour = EXCLUDED.day_start_hour,
                day_end_hour = EXCLUDED.day_end_hour, default_reminder_minutes = EXCLUDED.default_reminder_minutes,
                notifications_enabled = EXCLUDED.notifications_enabled
            """, logger: logger)
        return settings
    }
}
