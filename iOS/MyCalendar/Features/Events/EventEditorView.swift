import CalendarCore
import SwiftUI

/// Crear o editar una actividad: tipo, horario, fecha de entrega, aviso, ubicación y notas.
struct EventEditorView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    @State private var draft: CalendarEvent
    @State private var hasDueDate: Bool
    @State private var showLocationSearch = false
    @State private var confirmDelete = false
    @State private var errorMessage: String?
    private let isNew: Bool

    private static let reminderOptions = [0, 5, 10, 15, 30, 60, 120, 1440, 2880]

    init(event: CalendarEvent?, suggestedStart: Date? = nil, defaultReminder: Int? = 15) {
        if let event {
            _draft = State(initialValue: event)
            _hasDueDate = State(initialValue: event.dueDate != nil)
            isNew = false
        } else {
            let start = suggestedStart ?? Self.nextHalfHour()
            _draft = State(initialValue: CalendarEvent(title: "", kind: .task, start: start,
                                                       end: start.addingTimeInterval(3600),
                                                       reminderMinutes: defaultReminder))
            _hasDueDate = State(initialValue: false)
            isNew = true
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Título", text: $draft.title)
                        .font(.headline)
                    Picker("Tipo", selection: $draft.kind) {
                        ForEach(EventKind.allCases) { kind in
                            Label(kind.displayName, systemImage: kind.symbolName).tag(kind)
                        }
                    }
                }

                Section("Horario") {
                    DatePicker("Inicio", selection: $draft.start)
                    DatePicker("Fin", selection: $draft.end, in: draft.start.addingTimeInterval(60)...)
                    Toggle("Fecha de entrega", isOn: $hasDueDate.animation())
                    if hasDueDate {
                        DatePicker("Entrega", selection: dueDateBinding)
                    }
                }

                Section("Aviso") {
                    Picker("Recordatorio", selection: $draft.reminderMinutes) {
                        Text("Sin aviso").tag(Int?.none)
                        ForEach(Self.reminderOptions, id: \.self) { minutes in
                            Text(SpanishFormat.reminder(minutes: minutes)).tag(Int?.some(minutes))
                        }
                    }
                }

                Section("Ubicación") {
                    Button {
                        showLocationSearch = true
                    } label: {
                        Label(draft.location?.name ?? "Agregar ubicación",
                              systemImage: draft.location == nil ? "mappin.and.ellipse" : "mappin.circle.fill")
                    }
                    if draft.location != nil {
                        Button("Quitar ubicación", role: .destructive) { draft.location = nil }
                    }
                }

                Section("Notas") {
                    TextField("Detalles, enlaces, materiales…", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...8)
                }

                if !isNew {
                    Section {
                        Toggle("Completada", isOn: $draft.isCompleted)
                    }
                    Section {
                        Button("Eliminar actividad", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.background)
            .navigationTitle(isNew ? "Nueva actividad" : "Editar actividad")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .fontWeight(.semibold)
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: draft.start) { oldValue, newValue in
                // Mover el inicio conserva la duración.
                draft.end = newValue.addingTimeInterval(max(60, draft.end.timeIntervalSince(oldValue)))
            }
            .alert("No se puede guardar", isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .confirmationDialog("¿Eliminar esta actividad?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar", role: .destructive) {
                    store.delete(draft.id)
                    dismiss()
                }
            }
            .sheet(isPresented: $showLocationSearch) {
                LocationSearchView { draft.location = $0 }
            }
        }
        .tint(theme.accent)
        .environment(\.calendar, store.calendar)
    }

    private var dueDateBinding: Binding<Date> {
        Binding(get: { draft.dueDate ?? draft.end }, set: { draft.dueDate = $0 })
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func save() {
        var event = draft
        event.dueDate = hasDueDate ? (event.dueDate ?? event.end) : nil
        do {
            try event.validate()
            store.save(event)
            dismiss()
        } catch {
            // EventValidationError es CustomStringConvertible: da el mensaje en español.
            errorMessage = String(describing: error)
        }
    }

    private static func nextHalfHour(from date: Date = Date()) -> Date {
        let interval: TimeInterval = 30 * 60
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / interval).rounded(.up) * interval)
    }
}
