import CalendarCore
import Foundation
import Observation

/// Fuente de verdad de la app.
///
/// Rendimiento:
/// - Los datos derivados (layout de la semana, estadísticas, próximos eventos) se
///   calculan una vez por cambio y se guardan; las vistas solo los leen.
/// - Con `@Observable`, cada vista se redibuja solo si cambió lo que lee.
/// - Local primero: la UI nunca espera a la red; guardar en disco y sincronizar
///   ocurren después, agrupando cambios seguidos.
@MainActor
@Observable
final class CalendarStore {
    enum SyncState: Equatable {
        case localOnly
        case idle
        case syncing
        case synced(Date)
        case failed(String)
    }

    let calendar = Calendar.mondayFirst()

    private(set) var events: [CalendarEvent] = []
    private(set) var settings: UserSettings = .default
    private(set) var currentWeek: Week
    private(set) var weekLabel: String
    private(set) var dayNumbers: [Int]
    private(set) var todayIndex: Int?
    private(set) var layout: WeekLayout
    private(set) var weekStats: WeeklyStats = .empty
    private(set) var upcoming: [UpcomingItem] = []
    private(set) var hasUrgentReminder = false
    /// Aumenta con cada cambio de datos: las vistas lo usan como clave barata de `.task(id:)`.
    private(set) var revision = 0
    private(set) var now = Date()
    private(set) var syncState: SyncState = .localOnly

    /// Se llama si el servidor rechaza el token.
    @ObservationIgnored var onUnauthorized: (() -> Void)?

    @ObservationIgnored private var index: EventIndex
    @ObservationIgnored private var owner: DataOwner?
    @ObservationIgnored private var api: APIClient?
    @ObservationIgnored private var pendingUpserts = Set<UUID>()
    @ObservationIgnored private var pendingDeletes = Set<UUID>()
    @ObservationIgnored private var settingsDirty = false
    @ObservationIgnored private var lastSync: Date?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    private let cache = LocalCache()
    private let notifications = NotificationScheduler()

    init() {
        let calendar = Calendar.mondayFirst()
        let week = Week(containing: Date(), calendar: calendar)
        currentWeek = week
        weekLabel = SpanishFormat.weekRange(week, calendar: calendar)
        dayNumbers = week.days(calendar: calendar).map { calendar.component(.day, from: $0) }
        todayIndex = week.dayIndex(of: Date(), calendar: calendar)
        index = EventIndex(events: [], calendar: calendar)
        layout = WeekLayout(events: [], week: week, startHour: UserSettings.default.dayStartHour,
                            endHour: UserSettings.default.dayEndHour, calendar: calendar)
    }

    // MARK: - Ciclo de vida

    /// Carga los datos del dueño indicado (desde disco) y arranca la sincronización.
    func activate(owner newOwner: DataOwner, api: APIClient?) async {
        self.api = api
        if owner != newOwner {
            if let snapshot = await cache.load(), snapshot.owner == newOwner {
                apply(snapshot)
            } else {
                resetData(for: newOwner)
            }
            owner = newOwner
        }
        syncState = api == nil ? .localOnly : .idle
        now = Date()
        rebuild()
        scheduleSync(immediately: true)
    }

    /// Cierre de sesión: borra los datos locales y los avisos programados.
    func deactivate() async {
        syncTask?.cancel()
        saveTask?.cancel()
        api = nil
        owner = nil
        events = []
        pendingUpserts = []
        pendingDeletes = []
        lastSync = nil
        settingsDirty = false
        await cache.clear()
        rebuild()
    }

    func didBecomeActive() {
        let wasShowingToday = todayIndex != nil
        now = Date()
        if wasShowingToday { currentWeek = Week(containing: now, calendar: calendar) }
        rebuild()
        scheduleSync(immediately: true)
    }

    // MARK: - Navegación entre semanas

    func showWeek(offset: Int) {
        currentWeek = currentWeek.adding(weeks: offset, calendar: calendar)
        recomputeWeek()
    }

    func showWeek(containing date: Date) {
        currentWeek = Week(containing: date, calendar: calendar)
        recomputeWeek()
    }

    // MARK: - Consultas

    func event(id: UUID) -> CalendarEvent? {
        events.first { $0.id == id }
    }

    /// Actividades con aviso en los próximos `days` días, ordenadas por hora del aviso.
    func upcomingReminders(days: Int = 7) -> [CalendarEvent] {
        let limit = now.addingTimeInterval(TimeInterval(days * 86_400))
        return events
            .filter { event in
                guard !event.isCompleted, let date = event.reminderDate else { return false }
                return date > now && date < limit
            }
            .sorted { ($0.reminderDate ?? $0.start) < ($1.reminderDate ?? $1.start) }
    }

    // MARK: - Cambios

    func save(_ event: CalendarEvent) {
        var event = event
        event.title = event.title.trimmingCharacters(in: .whitespacesAndNewlines)
        event.updatedAt = Date()
        if event.isCompleted, event.completedAt == nil { event.completedAt = Date() }
        if !event.isCompleted { event.completedAt = nil }

        if let position = events.firstIndex(where: { $0.id == event.id }) {
            events[position] = event
        } else {
            events.append(event)
        }
        if isRemote { pendingUpserts.insert(event.id) }
        if event.reminderMinutes != nil, settings.notificationsEnabled {
            Task { await NotificationScheduler.requestAuthorization() }
        }
        didMutate()
    }

    func toggleCompletion(_ id: UUID) {
        guard var event = event(id: id) else { return }
        event.isCompleted.toggle()
        save(event)
    }

    func delete(_ id: UUID) {
        events.removeAll { $0.id == id }
        if isRemote {
            pendingUpserts.remove(id)
            pendingDeletes.insert(id)
        }
        didMutate()
    }

    func updateSettings(_ newValue: UserSettings) {
        guard newValue != settings, newValue.isValid else { return }
        settings = newValue
        if isRemote { settingsDirty = true }
        didMutate()
    }

    // MARK: - Derivados

    private var isRemote: Bool {
        if case .user = owner { return true }
        return false
    }

    private func didMutate() {
        rebuild()
        persistSoon()
        scheduleSync()
    }

    private func rebuild() {
        index = EventIndex(events: events, calendar: calendar)
        revision &+= 1
        recomputeWeek()
        upcoming = Upcoming.items(from: events, now: now, calendar: calendar, limit: 3)
        hasUrgentReminder = upcoming.contains(where: \.isUrgent) || events.contains { event in
            guard !event.isCompleted, let date = event.reminderDate else { return false }
            return date > now && date.timeIntervalSince(now) < 86_400
        }
        notifications.reschedule(events: events, enabled: settings.notificationsEnabled, now: now, calendar: calendar)
    }

    private func recomputeWeek() {
        let weekEvents = index.events(in: currentWeek)
        let newLayout = WeekLayout(events: weekEvents, week: currentWeek, startHour: settings.dayStartHour,
                                   endHour: settings.dayEndHour, calendar: calendar)
        if newLayout != layout { layout = newLayout }
        let newStats = WeeklyStats(events: weekEvents, week: currentWeek, now: now, calendar: calendar)
        if newStats != weekStats { weekStats = newStats }
        weekLabel = SpanishFormat.weekRange(currentWeek, calendar: calendar)
        dayNumbers = currentWeek.days(calendar: calendar).map { calendar.component(.day, from: $0) }
        todayIndex = currentWeek.dayIndex(of: now, calendar: calendar)
    }

    // MARK: - Persistencia

    private func apply(_ snapshot: Snapshot) {
        events = snapshot.events
        settings = snapshot.settings
        pendingUpserts = snapshot.pendingUpserts
        pendingDeletes = snapshot.pendingDeletes
        settingsDirty = snapshot.settingsDirty
        lastSync = snapshot.lastSync
    }

    private func resetData(for owner: DataOwner) {
        events = owner == .local
            ? SampleData.events(for: Week(containing: Date(), calendar: calendar), calendar: calendar)
            : []
        settings = UserSettings(theme: settings.theme)
        pendingUpserts = []
        pendingDeletes = []
        settingsDirty = false
        lastSync = nil
        persistSoon()
    }

    private func persistSoon() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self, let owner = self.owner else { return }
            let snapshot = Snapshot(owner: owner, events: self.events, settings: self.settings,
                                    pendingUpserts: self.pendingUpserts, pendingDeletes: self.pendingDeletes,
                                    settingsDirty: self.settingsDirty, lastSync: self.lastSync)
            await self.cache.save(snapshot)
        }
    }

    // MARK: - Sincronización

    private func scheduleSync(immediately: Bool = false) {
        guard api != nil else { return }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            if !immediately { try? await Task.sleep(for: .seconds(1)) }
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    /// Envía los cambios pendientes y luego trae los del servidor desde la última sincronización.
    func sync() async {
        guard let api else { return }
        syncState = .syncing
        do {
            for id in pendingDeletes {
                try await api.deleteEvent(id)
                pendingDeletes.remove(id)
            }

            for id in pendingUpserts {
                guard let local = event(id: id) else {
                    pendingUpserts.remove(id)
                    continue
                }
                do {
                    let saved = try await api.upsert(local)
                    // Si el usuario lo editó mientras viajaba, queda pendiente para la próxima vuelta.
                    if let position = events.firstIndex(where: { $0.id == id }), events[position] == local {
                        events[position] = saved
                        pendingUpserts.remove(id)
                    } else if event(id: id) == nil {
                        pendingUpserts.remove(id)
                    }
                } catch APIError.conflict {
                    pendingUpserts.remove(id)
                    events.removeAll { $0.id == id }
                }
            }

            if settingsDirty {
                _ = try await api.saveSettings(settings)
                settingsDirty = false
            } else if lastSync == nil {
                settings = try await api.settings()
            }

            // 2 min de solape: cubre transacciones que confirmaron tarde en el servidor.
            let isFullSync = lastSync == nil
            let changes = try await api.changes(since: lastSync?.addingTimeInterval(-120))
            merge(changes, full: isFullSync)
            lastSync = changes.serverTime
            syncState = .synced(Date())
        } catch is CancellationError {
            syncState = .idle
        } catch APIError.unauthorized {
            syncState = .failed(APIError.unauthorized.errorDescription ?? "")
            onUnauthorized?()
            return
        } catch {
            syncState = .failed("Sin conexión: los cambios se guardan y se enviarán después.")
        }
        rebuild()
        persistSoon()
    }

    private func merge(_ changes: EventChanges, full: Bool) {
        var byID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        if full {
            // En la primera sincronización el servidor manda, salvo lo pendiente de subir.
            byID = byID.filter { pendingUpserts.contains($0.key) }
        }
        for event in changes.events where !pendingUpserts.contains(event.id) && !pendingDeletes.contains(event.id) {
            byID[event.id] = event
        }
        for id in changes.deletedIDs where !pendingUpserts.contains(id) {
            byID[id] = nil
        }
        events = Array(byID.values)
    }
}
