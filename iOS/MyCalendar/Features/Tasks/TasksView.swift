import CalendarCore
import SwiftUI

/// Pestaña "Mis Tareas": actividades agrupadas (Vencidas, Hoy, Mañana…) con filtros.
struct TasksView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var filter: TaskFilter = .pending
    @State private var kind: EventKind?
    @State private var sections: [TaskSection] = []
    @State private var detail: EventRef?
    @State private var creating = false

    private struct GroupingKey: Equatable {
        let revision: Int
        let filter: TaskFilter
        let kind: EventKind?
    }

    var body: some View {
        VStack(spacing: 12) {
            ScreenHeader(title: "Mis Tareas") {
                HStack(spacing: 12) {
                    kindMenu
                    HeaderIconButton(systemImage: "plus", label: "Nueva actividad", filled: true) { creating = true }
                }
            }
            Picker("Filtro", selection: $filter) {
                ForEach(TaskFilter.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.events) { event in
                            TaskRow(event: event,
                                    onToggle: { withAnimation(.snappy) { store.toggleCompletion(event.id) } },
                                    onOpen: { detail = EventRef(id: event.id) })
                                .swipeActions(edge: .trailing) {
                                    Button("Eliminar", systemImage: "trash", role: .destructive) {
                                        store.delete(event.id)
                                    }
                                }
                                .swipeActions(edge: .leading) {
                                    Button(event.isCompleted ? "Pendiente" : "Completar",
                                           systemImage: event.isCompleted ? "arrow.uturn.backward" : "checkmark") {
                                        store.toggleCompletion(event.id)
                                    }
                                    .tint(theme.accent)
                                }
                        }
                    } header: {
                        Text(section.title)
                            .foregroundStyle(section.id == "0" ? theme.urgent : theme.textSecondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay {
                if sections.isEmpty {
                    ContentUnavailableView(emptyTitle, systemImage: "checkmark.circle",
                                           description: Text("Toca + para agregar una actividad."))
                }
            }
        }
        // Se reagrupa solo cuando cambian los datos o los filtros, nunca en cada render.
        .task(id: GroupingKey(revision: store.revision, filter: filter, kind: kind)) {
            sections = TaskGrouping.sections(events: store.events, filter: filter, kind: kind,
                                             now: store.now, calendar: store.calendar)
        }
        .sheet(item: $detail) { EventDetailView(eventID: $0.id) }
        .sheet(isPresented: $creating) {
            EventEditorView(event: nil, defaultReminder: store.settings.defaultReminderMinutes)
        }
    }

    private var emptyTitle: String {
        switch filter {
        case .pending: "Nada pendiente"
        case .completed: "Aún no completas actividades"
        case .all: "Sin actividades"
        }
    }

    private var kindMenu: some View {
        Menu {
            Picker("Tipo", selection: $kind) {
                Text("Todos los tipos").tag(EventKind?.none)
                ForEach(EventKind.allCases) { kind in
                    Label(kind.displayName, systemImage: kind.symbolName).tag(EventKind?.some(kind))
                }
            }
        } label: {
            Image(systemName: kind == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(theme.accent)
                .frame(width: 54, height: 54)
                .background(theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .accessibilityLabel("Filtrar por tipo")
    }
}

private struct TaskRow: View {
    let event: CalendarEvent
    let onToggle: () -> Void
    let onOpen: () -> Void
    @Environment(CalendarStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let item = Upcoming.item(for: event, now: store.now, calendar: store.calendar)
        let overdue = event.isOverdue(now: store.now)
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: event.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24))
                    .foregroundStyle(event.isCompleted ? theme.checkColor(for: event.kind) : theme.textSecondary)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: event.isCompleted) { _, done in done }
            .accessibilityLabel(event.isCompleted ? "Marcar como pendiente" : "Marcar como completada")

            Button(action: onOpen) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(event.isCompleted ? theme.textSecondary : theme.textPrimary)
                            .strikethrough(event.isCompleted, color: theme.textSecondary)
                        Text(item.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(overdue ? theme.urgent : theme.textSecondary)
                    }
                    Spacer(minLength: 8)
                    if overdue {
                        BadgeCapsule(text: "Vencida", urgent: true)
                    } else if !event.isCompleted, event.dueDate != nil {
                        BadgeCapsule(text: item.badge, urgent: item.isUrgent)
                    }
                    KindIcon(kind: event.kind, size: 30)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
