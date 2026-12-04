import CalendarCore
import SwiftUI
import UIKit
import UserNotifications

/// Campana: estado de los permisos y avisos programados para los próximos 7 días.
struct NotificationsView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var detail: EventRef?

    var body: some View {
        NavigationStack {
            List {
                if status != .authorized && status != .provisional {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Los avisos están desactivados", systemImage: "bell.slash.fill")
                                .font(.headline)
                                .foregroundStyle(theme.urgent)
                            Text("Actívalos para que te recordemos tus clases y entregas.")
                                .font(.subheadline)
                                .foregroundStyle(theme.textSecondary)
                            Button(status == .denied ? "Abrir Ajustes" : "Activar avisos") {
                                if status == .denied {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                } else {
                                    Task {
                                        await NotificationScheduler.requestAuthorization()
                                        status = await NotificationScheduler.authorizationStatus()
                                    }
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
                    }
                }

                let reminders = store.upcomingReminders()
                Section("Próximos 7 días") {
                    if reminders.isEmpty {
                        Text("No hay avisos programados.")
                            .foregroundStyle(theme.textSecondary)
                    }
                    ForEach(reminders) { event in
                        Button { detail = EventRef(id: event.id) } label: {
                            HStack(spacing: 12) {
                                KindIcon(kind: event.kind, size: 34,
                                         urgent: event.dueDate.map { $0.timeIntervalSince(store.now) < 86_400 } ?? false)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(event.title)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(theme.textPrimary)
                                    if let date = event.reminderDate {
                                        Text("Aviso: \(SpanishFormat.shortDate(date, calendar: store.calendar)), \(SpanishFormat.time(date, calendar: store.calendar))")
                                            .font(.subheadline)
                                            .foregroundStyle(theme.textSecondary)
                                    }
                                }
                                Spacer()
                                BadgeCapsule(text: SpanishFormat.relativeDays(from: store.now, to: event.relevantDate,
                                                                              calendar: store.calendar))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background)
            .navigationTitle("Notificaciones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .task { status = await NotificationScheduler.authorizationStatus() }
            .sheet(item: $detail) { EventDetailView(eventID: $0.id) }
        }
        .tint(theme.accent)
    }
}

/// Hoja del selector "29 sep – 5 oct, 2025 ⌄".
struct WeekPickerSheet: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var date: Date

    init(initialDate: Date) {
        _date = State(initialValue: initialDate)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                DatePicker("Semana", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.calendar, store.calendar)
                    .environment(\.locale, Locale(identifier: "es"))
                    .onChange(of: date) { _, newValue in
                        store.showWeek(containing: newValue)
                        dismiss()
                    }
                HStack(spacing: 12) {
                    navButton("Anterior", symbol: "chevron.left") { store.showWeek(offset: -1) }
                    navButton("Hoy", symbol: "calendar") { store.showWeek(containing: Date()) }
                    navButton("Siguiente", symbol: "chevron.right") { store.showWeek(offset: 1) }
                }
            }
            .padding(16)
            .navigationTitle(store.weekLabel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .tint(theme.accent)
        .presentationDetents([.medium, .large])
    }

    private func navButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}
