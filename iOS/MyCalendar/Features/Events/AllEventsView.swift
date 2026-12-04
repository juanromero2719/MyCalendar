import CalendarCore
import MapKit
import SwiftUI

/// "Ver todos": todas las actividades desde hoy, en lista o en el mapa.
struct AllEventsView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case list = "Lista"
        case map = "Mapa"
        var id: String { rawValue }
    }

    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var mode: Mode = .list
    @State private var days: [DayGroup] = []
    @State private var selected: EventRef?

    struct DayGroup: Identifiable {
        let id: Date
        let title: String
        let events: [CalendarEvent]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Vista", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(16)

                switch mode {
                case .list: list
                case .map: EventsMapView(events: store.events) { selected = EventRef(id: $0) }
                }
            }
            .background(theme.background)
            .navigationTitle("Todos los eventos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .sheet(item: $selected) { EventDetailView(eventID: $0.id) }
            .task(id: store.revision) { days = Self.group(store.events, now: store.now, calendar: store.calendar) }
        }
        .tint(theme.accent)
    }

    private var list: some View {
        List {
            ForEach(days) { day in
                Section(day.title) {
                    ForEach(day.events) { event in
                        Button { selected = EventRef(id: event.id) } label: {
                            EventRow(event: event)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .overlay {
            if days.isEmpty {
                ContentUnavailableView("Sin actividades próximas", systemImage: "calendar",
                                       description: Text("Toca + para agregar una."))
            }
        }
    }

    /// Agrupa por día desde hoy. Se calcula solo cuando cambian los datos (`revision`).
    static func group(_ events: [CalendarEvent], now: Date, calendar: Calendar) -> [DayGroup] {
        let today = calendar.startOfDay(for: now)
        let byDay = Dictionary(grouping: events.filter { $0.relevantDate >= today }) {
            calendar.startOfDay(for: $0.relevantDate)
        }
        return byDay.keys.sorted().map { day in
            let title = day == today ? "Hoy · \(SpanishFormat.shortDate(day, calendar: calendar))"
                                     : SpanishFormat.shortDate(day, calendar: calendar)
            return DayGroup(id: day, title: title,
                            events: byDay[day, default: []].sorted { $0.relevantDate < $1.relevantDate })
        }
    }
}

/// Fila reutilizable de actividad (lista "Ver todos" y búsqueda).
struct EventRow: View {
    let event: CalendarEvent
    @Environment(CalendarStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let item = Upcoming.item(for: event, now: store.now, calendar: store.calendar)
        HStack(spacing: 12) {
            KindIcon(kind: event.kind, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                    .strikethrough(event.isCompleted, color: theme.textSecondary)
                Text(item.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
            }
            Spacer(minLength: 8)
            if event.isCompleted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.checkColor(for: event.kind))
            } else if event.location != nil {
                Image(systemName: "mappin.circle").foregroundStyle(theme.textSecondary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Mapa con todas las actividades que tienen ubicación.
struct EventsMapView: View {
    let onSelect: (UUID) -> Void
    @Environment(\.theme) private var theme
    @Environment(CalendarStore.self) private var store
    @State private var position: MapCameraPosition = .automatic
    @State private var selection: UUID?
    private let pins: [Pin]

    struct Pin: Identifiable {
        let id: UUID
        let title: String
        let kind: EventKind
        let coordinate: CLLocationCoordinate2D
    }

    init(events: [CalendarEvent], onSelect: @escaping (UUID) -> Void) {
        self.onSelect = onSelect
        self.pins = events.compactMap { event in
            guard let location = event.location, !event.isCompleted else { return nil }
            return Pin(id: event.id, title: event.title, kind: event.kind,
                       coordinate: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude))
        }
    }

    var body: some View {
        Map(position: $position, selection: $selection) {
            ForEach(pins) { pin in
                Marker(pin.title, systemImage: pin.kind.symbolName, coordinate: pin.coordinate)
                    .tint(theme.palette(pin.kind).accent)
                    .tag(pin.id)
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .overlay {
            if pins.isEmpty {
                ContentUnavailableView("Sin ubicaciones", systemImage: "map",
                                       description: Text("Agrega una ubicación a tus actividades para verlas aquí."))
                    .background(.ultraThinMaterial)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let id = selection, let event = store.event(id: id) {
                Button { onSelect(id) } label: {
                    EventRow(event: event).card(padding: 14)
                }
                .buttonStyle(.plain)
                .padding(16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: selection)
    }
}
