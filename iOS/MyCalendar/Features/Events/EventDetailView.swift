import CalendarCore
import MapKit
import SwiftUI

/// Detalle de una actividad con mapa, aviso y acción de completar.
struct EventDetailView: View {
    let eventID: UUID
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var editing = false

    var body: some View {
        NavigationStack {
            Group {
                if let event = store.event(id: eventID) {
                    content(event)
                        .sheet(isPresented: $editing) {
                            EventEditorView(event: event)
                        }
                } else {
                    ContentUnavailableView("Actividad eliminada", systemImage: "trash",
                                           description: Text("Esta actividad ya no existe."))
                }
            }
            .background(theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
                if store.event(id: eventID) != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Editar") { editing = true }
                    }
                }
            }
        }
        .tint(theme.accent)
        .presentationDetents([.medium, .large])
    }

    private func content(_ event: CalendarEvent) -> some View {
        let calendar = store.calendar
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    KindIcon(kind: event.kind, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.title2.bold())
                            .foregroundStyle(theme.textPrimary)
                            .strikethrough(event.isCompleted, color: theme.textSecondary)
                        Text(event.kind.displayName)
                            .font(.subheadline)
                            .foregroundStyle(theme.textSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    DetailRow(symbol: "clock",
                              text: "\(SpanishFormat.shortDate(event.start, calendar: calendar)) • "
                                  + SpanishFormat.timeRange(event.start, event.end, calendar: calendar))
                    if let due = event.dueDate {
                        DetailRow(symbol: "flag.fill",
                                  text: "Entrega: \(SpanishFormat.shortDate(due, calendar: calendar)), "
                                      + SpanishFormat.time(due, calendar: calendar),
                                  tint: event.isOverdue(now: store.now) ? theme.urgent : nil)
                    }
                    DetailRow(symbol: "bell", text: SpanishFormat.reminder(minutes: event.reminderMinutes))
                    if let location = event.location {
                        DetailRow(symbol: "mappin.and.ellipse", text: location.name)
                    }
                }
                .card()

                if let location = event.location {
                    LocationPreview(location: location, title: event.title, tint: theme.palette(event.kind).accent)
                }

                if !event.notes.isEmpty {
                    Text(event.notes)
                        .font(.body)
                        .foregroundStyle(theme.textPrimary)
                        .card()
                }

                Button {
                    withAnimation(.snappy) { store.toggleCompletion(event.id) }
                } label: {
                    Label(event.isCompleted ? "Marcar como pendiente" : "Marcar como completada",
                          systemImage: event.isCompleted ? "arrow.uturn.backward.circle" : "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(event.isCompleted ? theme.accent : .white)
                        .background(event.isCompleted ? theme.accentSoft : theme.accent,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: event.isCompleted)
            }
            .padding(16)
        }
    }
}

private struct DetailRow: View {
    let symbol: String
    let text: String
    var tint: Color?
    @Environment(\.theme) private var theme

    var body: some View {
        Label {
            Text(text).foregroundStyle(tint ?? theme.textPrimary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint ?? theme.accent)
        }
        .font(.body)
    }
}

/// Mapa estático (sin gestos) para no competir con el scroll; al tocarlo abre Mapas.
private struct LocationPreview: View {
    let location: EventLocation
    let title: String
    let tint: Color

    private var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
    }

    var body: some View {
        Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 700, longitudinalMeters: 700)),
            interactionModes: []) {
            Marker(location.name, coordinate: coordinate).tint(tint)
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture(perform: openInMaps)
        .accessibilityLabel("Mapa de \(location.name). Toca para abrir en Mapas.")
        .accessibilityAddTraits(.isButton)
    }

    private func openInMaps() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = location.name
        item.openInMaps()
    }
}
