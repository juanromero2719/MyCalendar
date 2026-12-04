import CalendarCore
import SwiftUI

/// Pestaña "Horario": la pantalla "Mi Semana" del mockup.
struct ScheduleView: View {
    @Binding var selectedTab: AppTab
    @Environment(CalendarStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var sheet: Sheet?
    @State private var slideEdge: Edge = .trailing

    enum Sheet: Identifiable {
        case newEvent(Date?)
        case detail(UUID)
        case weekPicker
        case notifications
        case allEvents

        var id: String {
            switch self {
            case .newEvent(let date): "new-\(date?.timeIntervalSince1970 ?? 0)"
            case .detail(let id): "detail-\(id)"
            case .weekPicker: "week"
            case .notifications: "notifications"
            case .allEvents: "all"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                WeekSummaryCard(stats: store.weekStats)
                    .padding(.horizontal, 16)
                WeekGridView(layout: store.layout, dayNumbers: store.dayNumbers, todayIndex: store.todayIndex,
                             calendar: store.calendar,
                             onSelect: { sheet = .detail($0.id) },
                             onCreate: { sheet = .newEvent($0) })
                    .id(store.currentWeek)
                    .transition(.push(from: slideEdge))
                    .padding(.horizontal, 8)
                    .simultaneousGesture(weekSwipe)
                UpcomingCard(items: store.upcoming,
                             onSelect: { sheet = .detail($0) },
                             onSeeAll: { sheet = .allEvents })
                    .padding(.horizontal, 16)
                WeeklyProgressCard(stats: store.weekStats, onOpenStats: { selectedTab = .stats })
                    .padding(.horizontal, 16)
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newEvent(let start):
                EventEditorView(event: nil, suggestedStart: start,
                                defaultReminder: store.settings.defaultReminderMinutes)
            case .detail(let id):
                EventDetailView(eventID: id)
            case .weekPicker:
                WeekPickerSheet(initialDate: store.currentWeek.start)
            case .notifications:
                NotificationsView()
            case .allEvents:
                AllEventsView()
            }
        }
    }

    private var header: some View {
        ZStack(alignment: .top) {
            if theme.kind == .pink {
                HeartDoodle().offset(y: -6)
            }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mi Semana")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(theme.textPrimary)
                    Button {
                        sheet = .weekPicker
                    } label: {
                        HStack(spacing: 8) {
                            Text(store.weekLabel).font(.title3)
                            Image(systemName: "chevron.down").font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Cambiar de semana")
                }
                Spacer(minLength: 8)
                HStack(spacing: 12) {
                    HeaderIconButton(systemImage: "bell", label: "Notificaciones",
                                     showsDot: store.hasUrgentReminder) { sheet = .notifications }
                    HeaderIconButton(systemImage: "plus", label: "Nueva actividad", filled: true) {
                        sheet = .newEvent(nil)
                    }
                }
            }
            .padding(.top, theme.kind == .pink ? 34 : 8)
        }
        .padding(.horizontal, 16)
    }

    /// Deslizar horizontalmente cambia de semana sin bloquear el scroll vertical.
    private var weekSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let dx = value.translation.width
                guard abs(dx) > 60, abs(dx) > abs(value.translation.height) * 1.5 else { return }
                slideEdge = dx < 0 ? .trailing : .leading
                withAnimation(.snappy(duration: 0.28)) {
                    store.showWeek(offset: dx < 0 ? 1 : -1)
                }
            }
    }
}

// MARK: - Tarjetas

struct WeekSummaryCard: View {
    let stats: WeeklyStats
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "checkmark")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(theme.success.gradient, in: Circle())
            VStack(alignment: .leading, spacing: 10) {
                Text("**\(stats.completed)** de **\(stats.total)** actividades completadas")
                    .font(.system(size: 17))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                HStack(spacing: 14) {
                    ProgressBar(fraction: stats.fraction, height: 14)
                    Text("\(stats.percent)%")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
        }
        .card(padding: 20)
        .accessibilityElement(children: .combine)
    }
}

struct UpcomingCard: View {
    let items: [UpcomingItem]
    let onSelect: (UUID) -> Void
    let onSeeAll: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "calendar")
                    .font(.title3)
                    .foregroundStyle(theme.textPrimary)
                Text("Próximos eventos")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button(action: onSeeAll) {
                    Label("Ver todos", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .font(.body)
                        .foregroundStyle(theme.accent)
                }
                .buttonStyle(.plain)
            }

            if items.isEmpty {
                Text("No tienes actividades pendientes. ¡Buen trabajo!")
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { offset, item in
                        if offset > 0 { Divider().overlay(theme.gridLine) }
                        UpcomingRow(item: item) { onSelect(item.id) }
                    }
                }
            }
        }
        .card(padding: 18)
    }
}

struct UpcomingRow: View {
    let item: UpcomingItem
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                KindIcon(kind: item.event.kind, size: 40, urgent: item.isUrgent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.event.title)
                        .font(.headline.weight(.medium))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                BadgeCapsule(text: item.badge, urgent: item.isUrgent)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.accent)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct WeeklyProgressCard: View {
    let stats: WeeklyStats
    let onOpenStats: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "chart.bar.fill")
                    .foregroundStyle(theme.accent)
                Text("Tu progreso semanal")
                    .font(.headline.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button(action: onOpenStats) {
                    Label("Ver estadísticas", systemImage: "arrow.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .font(.subheadline)
                        .foregroundStyle(theme.accent)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 14) {
                ProgressBar(fraction: stats.fraction, height: 16)
                Text("\(stats.percent)%")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(theme.textPrimary)
                    .monospacedDigit()
            }
        }
        .card(padding: 18)
    }
}

/// "Ver todos →": texto primero, ícono después.
struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon
        }
    }
}
