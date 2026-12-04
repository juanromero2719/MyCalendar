import CalendarCore
import Charts
import SwiftUI

/// Pestaña "Estadísticas" de la semana seleccionada.
/// Forma de cada dato: cifras sueltas → tarjetas; progreso → anillo;
/// actividades por día (dos estados) → barras apiladas con leyenda, detalle al tocar y tabla;
/// por tipo (magnitud) → barras horizontales de un solo color con etiqueta.
struct StatsView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let stats = store.weekStats
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(title: "Estadísticas", subtitle: store.weekLabel) {
                    WeekStepper()
                }
                ProgressRingCard(stats: stats)
                    .padding(.horizontal, 16)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    StatTile(title: "Completadas", value: "\(stats.completed)", symbol: "checkmark.circle.fill")
                    StatTile(title: "Pendientes", value: "\(stats.pending)", symbol: "circle.dashed")
                    StatTile(title: "Vencidas", value: "\(stats.overdue)", symbol: "exclamationmark.triangle.fill",
                             highlight: stats.overdue > 0)
                    StatTile(title: "Tiempo planeado", value: SpanishFormat.duration(minutes: stats.scheduledMinutes),
                             symbol: "clock.fill")
                }
                .padding(.horizontal, 16)
                DailyChartCard(stats: stats)
                    .padding(.horizontal, 16)
                KindBreakdownCard(stats: stats)
                    .padding(.horizontal, 16)
            }
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
    }
}

private struct WeekStepper: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            button("chevron.left", label: "Semana anterior") { store.showWeek(offset: -1) }
            button("chevron.right", label: "Semana siguiente") { store.showWeek(offset: 1) }
        }
    }

    private func button(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(theme.accent)
                .frame(width: 40, height: 40)
                .background(theme.card, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct ProgressRingCard: View {
    let stats: WeeklyStats
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 20) {
            ZStack {
                Circle().stroke(theme.track, lineWidth: 12)
                Circle()
                    .trim(from: 0, to: stats.fraction)
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.snappy(duration: 0.4), value: stats.fraction)
                Text("\(stats.percent)%")
                    .font(.title2.bold())
                    .foregroundStyle(theme.textPrimary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 6) {
                Text("Progreso semanal")
                    .font(.headline)
                    .foregroundStyle(theme.textPrimary)
                Text("\(stats.completed) de \(stats.total) actividades completadas")
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(theme.accent)
            }
        }
        .card(padding: 20)
        .accessibilityElement(children: .combine)
    }

    private var message: String {
        switch stats.percent {
        case _ where stats.total == 0: "Aún no hay actividades esta semana"
        case 100: "¡Semana completa!"
        case 70...: "¡Vas muy bien!"
        case 40...: "Buen ritmo, sigue así"
        default: "Cada paso cuenta"
        }
    }
}

private struct StatTile: View {
    let title: String
    let value: String
    let symbol: String
    var highlight = false
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(highlight ? theme.urgent : theme.accent)
            Text(value)
                .font(.title.bold())
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .monospacedDigit()
            Text(title)
                .font(.subheadline)
                .foregroundStyle(theme.textSecondary)
        }
        .card(padding: 16)
        .accessibilityElement(children: .combine)
    }
}

private struct DailyChartCard: View {
    let stats: WeeklyStats
    @Environment(\.theme) private var theme
    @State private var selectedDay: String?
    @State private var showTable = false

    private static let completedLabel = "Completadas"
    private static let pendingLabel = "Pendientes"

    private struct Segment: Identifiable {
        let id: String
        let day: String
        let status: String
        let start: Double
        let end: Double
    }

    private var maxTotal: Int { max(stats.perDay.map(\.total).max() ?? 0, 1) }

    /// Barras apiladas a mano para dejar una separación visual entre los dos estados.
    private var segments: [Segment] {
        let gap = Double(maxTotal) * 0.02
        return stats.perDay.flatMap { day -> [Segment] in
            let completed = Double(day.completed)
            let pendingStart = day.completed > 0 && day.pending > 0 ? completed + gap : completed
            return [
                Segment(id: "\(day.dayIndex)-c", day: day.label, status: Self.completedLabel, start: 0, end: completed),
                Segment(id: "\(day.dayIndex)-p", day: day.label, status: Self.pendingLabel,
                        start: pendingStart, end: pendingStart + Double(day.pending)),
            ]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Actividades por día")
                .font(.headline)
                .foregroundStyle(theme.textPrimary)

            if stats.total == 0 {
                ContentUnavailableView("Sin datos esta semana", systemImage: "chart.bar",
                                       description: Text("Agrega actividades para ver tu progreso."))
                    .frame(height: 200)
            } else {
                chart
                DisclosureGroup("Ver tabla", isExpanded: $showTable) {
                    table.padding(.top, 8)
                }
                .font(.subheadline)
                .tint(theme.accent)
            }
        }
        .card(padding: 18)
    }

    private var chart: some View {
        let yMax = Double(maxTotal) * 1.25
        let yStep = max(1, (Double(maxTotal) / 4).rounded(.up))
        return Chart {
            ForEach(segments) { segment in
                BarMark(x: .value("Día", segment.day),
                        yStart: .value("Desde", segment.start),
                        yEnd: .value("Hasta", segment.end),
                        width: .ratio(0.55))
                    .foregroundStyle(by: .value("Estado", segment.status))
                    .cornerRadius(4, style: .continuous)
            }
            if let selectedDay, let day = stats.perDay.first(where: { $0.label == selectedDay }) {
                RuleMark(x: .value("Día", selectedDay))
                    .foregroundStyle(theme.textSecondary.opacity(0.25))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, spacing: 4,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        tooltip(day)
                    }
            }
        }
        .chartForegroundStyleScale([Self.completedLabel: theme.chartCompleted, Self.pendingLabel: theme.chartPending])
        .chartXScale(domain: SpanishFormat.weekdaysShort)
        .chartXSelection(value: $selectedDay)
        .chartYScale(domain: 0...yMax)
        .chartYAxis {
            AxisMarks(position: .leading, values: .stride(by: yStep)) { _ in
                AxisGridLine().foregroundStyle(theme.gridLine)
                AxisValueLabel().foregroundStyle(theme.textSecondary)
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().foregroundStyle(theme.textSecondary)
            }
        }
        .chartLegend(position: .top, alignment: .leading, spacing: 8)
        .frame(height: 210)
        .accessibilityLabel("Actividades completadas y pendientes por día")
    }

    private func tooltip(_ day: WeeklyStats.DayStat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(day.label) · \(day.total) actividades").font(.caption.bold())
            Text("\(day.completed) completadas").font(.caption)
            Text("\(day.pending) pendientes").font(.caption)
        }
        .foregroundStyle(theme.textPrimary)
        .padding(8)
        .background(theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }

    private var table: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            GridRow {
                Text("Día").bold()
                Text(Self.completedLabel).bold()
                Text(Self.pendingLabel).bold()
            }
            ForEach(stats.perDay) { day in
                GridRow {
                    Text(day.label)
                    Text("\(day.completed)").monospacedDigit()
                    Text("\(day.pending)").monospacedDigit()
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(theme.textPrimary)
    }
}

private struct KindBreakdownCard: View {
    let stats: WeeklyStats
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Por tipo de actividad")
                .font(.headline)
                .foregroundStyle(theme.textPrimary)
            if stats.perKind.isEmpty {
                Text("Sin actividades esta semana.")
                    .font(.subheadline)
                    .foregroundStyle(theme.textSecondary)
            } else {
                let maxTotal = Double(stats.perKind.map(\.total).max() ?? 1)
                ForEach(stats.perKind) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            KindIcon(kind: item.kind, size: 28)
                            Text(item.kind.displayName)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(theme.textPrimary)
                            Spacer()
                            Text("\(item.completed)/\(item.total) · \(SpanishFormat.duration(minutes: item.minutes))")
                                .font(.subheadline)
                                .foregroundStyle(theme.textSecondary)
                                .monospacedDigit()
                        }
                        ProgressBar(fraction: Double(item.total) / maxTotal, height: 8)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card(padding: 18)
    }
}
