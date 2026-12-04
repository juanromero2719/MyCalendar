import CalendarCore
import SwiftUI

struct RootView: View {
    @Environment(SessionModel.self) private var session
    @Environment(CalendarStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                Color.clear
            case .signedOut:
                LoginView()
            case .local, .signedIn:
                MainTabView()
            }
        }
        .environment(\.theme, Theme.of(store.settings.theme))
        .preferredColorScheme(.light)
        .animation(.easeInOut(duration: 0.25), value: store.settings.theme)
        .task(id: session.state) {
            store.onUnauthorized = { [session] in session.sessionExpired() }
            if let owner = session.owner {
                await store.activate(owner: owner, api: session.api)
            } else if session.state == .signedOut {
                await store.deactivate()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, session.owner != nil { store.didBecomeActive() }
        }
    }
}

enum AppTab: CaseIterable, Hashable {
    case schedule, tasks, stats, settings

    var title: String {
        switch self {
        case .schedule: "Horario"
        case .tasks: "Mis Tareas"
        case .stats: "Estadísticas"
        case .settings: "Configuración"
        }
    }

    var symbol: String {
        switch self {
        case .schedule: "calendar"
        case .tasks: "checkmark.circle"
        case .stats: "chart.bar"
        case .settings: "gearshape"
        }
    }
}

/// Contenedor con barra de pestañas propia (la del mockup, con subrayado en Pink).
/// Solo se construye la pestaña visible: arranque y cambios de pestaña más rápidos.
struct MainTabView: View {
    @State private var tab: AppTab = .schedule

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .schedule: ScheduleView(selectedTab: $tab)
                case .tasks: TasksView()
                case .stats: StatsView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            AppTabBar(selection: $tab)
        }
        .background { ThemeBackground() }
    }
}

struct AppTabBar: View {
    @Binding var selection: AppTab
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let selected = tab == selection
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .symbolVariant(selected ? .fill : .none)
                            .font(.system(size: 22))
                            .frame(height: 28)
                        Text(tab.title)
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Capsule()
                            .fill(selected && theme.kind == .pink ? theme.accent : .clear)
                            .frame(width: 52, height: 3)
                    }
                    .foregroundStyle(selected ? theme.accent : theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.top, 10)
        .background(theme.card.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(theme.gridLine).frame(height: 1)
        }
    }
}
