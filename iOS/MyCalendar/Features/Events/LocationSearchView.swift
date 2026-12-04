import CalendarCore
import MapKit
import SwiftUI

/// Búsqueda de lugares con MapKit (no requiere permiso de ubicación).
struct LocationSearchView: View {
    let onPick: (EventLocation) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var isSearching = false

    struct Place: Identifiable, Sendable {
        let id = UUID()
        let name: String
        let subtitle: String
        let latitude: Double
        let longitude: Double
    }

    var body: some View {
        NavigationStack {
            List(results) { place in
                Button {
                    onPick(EventLocation(name: place.name, latitude: place.latitude, longitude: place.longitude))
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).foregroundStyle(theme.textPrimary)
                        if !place.subtitle.isEmpty {
                            Text(place.subtitle).font(.subheadline).foregroundStyle(theme.textSecondary)
                        }
                    }
                }
            }
            .overlay {
                if isSearching {
                    ProgressView()
                } else if results.isEmpty {
                    ContentUnavailableView(query.isEmpty ? "Busca un lugar" : "Sin resultados",
                                           systemImage: "magnifyingglass",
                                           description: Text("Ej.: Biblioteca, universidad, gimnasio…"))
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar lugar")
            .task(id: query) {
                // Espera a que el usuario deje de escribir antes de consultar.
                let text = query.trimmingCharacters(in: .whitespaces)
                guard text.count >= 2 else { results = []; return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                isSearching = true
                let found = await Self.search(text)
                isSearching = false
                guard !Task.isCancelled else { return }
                results = found
            }
            .navigationTitle("Ubicación")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
        }
        .tint(theme.accent)
    }

    private static func search(_ text: String) async -> [Place] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        let search = MKLocalSearch(request: request)
        return await withCheckedContinuation { continuation in
            search.start { @Sendable response, _ in
                let places = (response?.mapItems ?? []).prefix(20).map { item in
                    Place(name: item.name ?? "Lugar",
                          subtitle: item.placemark.title ?? "",
                          latitude: item.placemark.coordinate.latitude,
                          longitude: item.placemark.coordinate.longitude)
                }
                continuation.resume(returning: Array(places))
            }
        }
    }
}
