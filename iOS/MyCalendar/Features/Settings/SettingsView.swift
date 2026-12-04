import CalendarCore
import SwiftUI
import UIKit
import UserNotifications

/// Pestaña "Configuración": tema, horario, avisos y cuenta.
struct SettingsView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(SessionModel.self) private var session
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var confirmSignOut = false

    private static let reminderOptions = [0, 5, 10, 15, 30, 60, 1440]

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Configuración")
            Form {
                Section("Apariencia") {
                    HStack(spacing: 12) {
                        ForEach(ThemeKind.allCases) { kind in
                            ThemeOption(kind: kind, selected: store.settings.theme == kind) {
                                update(\.theme, kind)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    Stepper(value: binding(\.dayStartHour), in: 0...(store.settings.dayEndHour - 1)) {
                        LabeledContent("Inicio del día", value: SpanishFormat.hourLabel(store.settings.dayStartHour))
                    }
                    Stepper(value: binding(\.dayEndHour), in: (store.settings.dayStartHour + 1)...24) {
                        LabeledContent("Fin del día", value: SpanishFormat.hourLabel(store.settings.dayEndHour))
                    }
                } header: {
                    Text("Horario")
                } footer: {
                    Text("Rango de horas visible en \"Mi Semana\".")
                }

                Section {
                    Toggle("Avisos de actividades", isOn: binding(\.notificationsEnabled))
                    Picker("Aviso por defecto", selection: binding(\.defaultReminderMinutes)) {
                        Text("Sin aviso").tag(Int?.none)
                        ForEach(Self.reminderOptions, id: \.self) { minutes in
                            Text(SpanishFormat.reminder(minutes: minutes)).tag(Int?.some(minutes))
                        }
                    }
                    if notificationStatus == .denied {
                        Button("Permitir avisos en Ajustes") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    } else if notificationStatus == .notDetermined, store.settings.notificationsEnabled {
                        Button("Activar avisos") {
                            Task {
                                await NotificationScheduler.requestAuthorization()
                                notificationStatus = await NotificationScheduler.authorizationStatus()
                            }
                        }
                    }
                } header: {
                    Text("Notificaciones")
                } footer: {
                    if notificationStatus == .denied {
                        Text("Los avisos están desactivados para MyCalendar en los Ajustes del iPhone.")
                    }
                }

                Section("Cuenta") {
                    switch session.state {
                    case .signedIn(let profile):
                        LabeledContent("Nombre", value: profile.displayName ?? "—")
                        if let email = profile.email {
                            LabeledContent("Correo", value: email)
                        }
                        LabeledContent("Proveedor", value: profile.provider.displayName)
                        LabeledContent("Sincronización", value: syncText)
                    default:
                        LabeledContent("Modo", value: "Sin cuenta (solo este iPhone)")
                    }
                    Button(session.profile == nil ? "Iniciar sesión" : "Cerrar sesión", role: .destructive) {
                        confirmSignOut = true
                    }
                }

                Section {
                    LabeledContent("Versión", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                }
            }
            .scrollContentBackground(.hidden)
        }
        .tint(theme.accent)
        .task { notificationStatus = await NotificationScheduler.authorizationStatus() }
        .confirmationDialog(session.profile == nil
                                ? "Al iniciar sesión se reemplazan los datos de ejemplo de este iPhone."
                                : "Se borrarán los datos guardados en este iPhone. Tus actividades siguen en tu cuenta.",
                            isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button(session.profile == nil ? "Ir a iniciar sesión" : "Cerrar sesión", role: .destructive) {
                Task { await session.signOut() }
            }
        }
    }

    private var syncText: String {
        switch store.syncState {
        case .localOnly: "Solo local"
        case .idle: "En espera"
        case .syncing: "Sincronizando…"
        case .synced(let date): "Al día · \(SpanishFormat.time(date, calendar: store.calendar))"
        case .failed(let message): message
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<UserSettings, Value>) -> Binding<Value> {
        Binding(get: { store.settings[keyPath: keyPath] }, set: { update(keyPath, $0) })
    }

    private func update<Value>(_ keyPath: WritableKeyPath<UserSettings, Value>, _ value: Value) {
        var settings = store.settings
        settings[keyPath: keyPath] = value
        store.updateSettings(settings)
    }
}

/// Tarjeta para elegir tema con una mini vista previa de sus colores.
private struct ThemeOption: View {
    let kind: ThemeKind
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let preview = Theme.of(kind)
        Button(action: action) {
            VStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(preview.accent).frame(width: 46, height: 6)
                    HStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4).fill(preview.palette(.lecture).fill)
                        RoundedRectangle(cornerRadius: 4).fill(preview.palette(.work).fill)
                        RoundedRectangle(cornerRadius: 4).fill(preview.palette(.task).fill)
                    }
                    .frame(height: 26)
                    Capsule().fill(preview.track)
                        .overlay(alignment: .leading) { Capsule().fill(preview.accent).frame(width: 40) }
                        .frame(height: 6)
                }
                .padding(10)
                .background(preview.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Label(kind.displayName, systemImage: selected ? "checkmark.circle.fill" : "circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(selected ? preview.accent : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(8)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? preview.accent : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tema \(kind.displayName)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
