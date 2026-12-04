import CalendarCore
import Foundation

/// A quién pertenecen los datos guardados en el dispositivo.
enum DataOwner: Codable, Equatable, Sendable {
    case local
    case user(UUID)
}

/// Todo lo que se persiste en disco: la app arranca mostrando esto sin tocar la red.
struct Snapshot: Codable, Sendable {
    var owner: DataOwner
    var events: [CalendarEvent]
    var settings: UserSettings
    var pendingUpserts: Set<UUID>
    var pendingDeletes: Set<UUID>
    var settingsDirty: Bool
    var lastSync: Date?
}

/// Lectura/escritura del snapshot fuera del hilo principal (actor), con escritura
/// atómica y protección de datos del sistema.
actor LocalCache {
    private let url: URL

    init(filename: String = "calendar-cache.json") {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        url = folder.appendingPathComponent(filename)
    }

    func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func save(_ snapshot: Snapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}
