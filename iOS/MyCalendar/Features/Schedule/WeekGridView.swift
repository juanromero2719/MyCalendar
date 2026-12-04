import CalendarCore
import SwiftUI

/// Horario semanal (7 columnas × horas visibles).
///
/// Rendimiento: las líneas, el resaltado de hoy y las etiquetas de hora se dibujan
/// en un único `Canvas` (una sola capa, sin cientos de vistas). Los bloques usan
/// posiciones ya calculadas por `WeekLayout`; aquí solo se multiplica por la escala.
struct WeekGridView: View {
    let layout: WeekLayout
    let dayNumbers: [Int]
    let todayIndex: Int?
    let calendar: Calendar
    let onSelect: (CalendarEvent) -> Void
    let onCreate: (Date) -> Void

    @Environment(\.theme) private var theme

    static let timeColumnWidth: CGFloat = 44
    static let hourHeight: CGFloat = 56
    private var minuteHeight: CGFloat { Self.hourHeight / 60 }
    private var hours: Int { layout.endHour - layout.startHour }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(theme.gridLine).frame(height: 1)
            GeometryReader { proxy in
                let dayWidth = (proxy.size.width - Self.timeColumnWidth) / 7
                ZStack(alignment: .topLeading) {
                    GridCanvas(hours: hours, startHour: layout.startHour, todayIndex: todayIndex,
                               line: theme.gridLine, today: theme.todayColumn.opacity(0.6),
                               label: theme.textPrimary, timeColumnWidth: Self.timeColumnWidth,
                               hourHeight: Self.hourHeight)
                        .equatable()
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            createEvent(at: location, dayWidth: dayWidth)
                        }

                    ForEach(layout.items) { item in
                        let laneWidth = dayWidth / CGFloat(item.laneCount)
                        EventBlock(event: item.event,
                                   timeText: SpanishFormat.timeRange(item.event.start, item.event.end, calendar: calendar),
                                   height: CGFloat(item.durationMinutes) * minuteHeight)
                            .frame(width: max(laneWidth - 3, 4),
                                   height: max(CGFloat(item.durationMinutes) * minuteHeight - 3, 12))
                            .offset(x: Self.timeColumnWidth + CGFloat(item.dayIndex) * dayWidth
                                        + CGFloat(item.lane) * laneWidth + 1.5,
                                    y: CGFloat(item.startMinute) * minuteHeight + 1.5)
                            .onTapGesture { onSelect(item.event) }
                    }
                }
            }
            .frame(height: CGFloat(hours) * Self.hourHeight)
        }
        .background(theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.04), radius: 10, y: 3)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: Self.timeColumnWidth)
            ForEach(0..<7, id: \.self) { index in
                let isToday = index == todayIndex
                VStack(spacing: 4) {
                    Text(SpanishFormat.weekdaysShort[index])
                        .font(.system(size: 15))
                    Text("\(dayNumbers[index])")
                        .font(.system(size: 15, weight: isToday ? .semibold : .regular))
                        .foregroundStyle(isToday ? .white : theme.textPrimary)
                        .frame(minWidth: 30, minHeight: 22)
                        .background(isToday ? theme.accent : .clear, in: Capsule())
                }
                .foregroundStyle(theme.textPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isToday ? theme.todayColumn : .clear)
                .overlay(alignment: .leading) {
                    Rectangle().fill(theme.gridLine).frame(width: 1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isToday ? .isSelected : [])
            }
        }
    }

    /// Tocar un hueco vacío propone una actividad en ese día y hora.
    private func createEvent(at location: CGPoint, dayWidth: CGFloat) {
        guard location.x > Self.timeColumnWidth else { return }
        let day = min(6, max(0, Int((location.x - Self.timeColumnWidth) / dayWidth)))
        let hour = layout.startHour + max(0, min(hours - 1, Int(location.y / Self.hourHeight)))
        let base = layout.week.day(day, calendar: calendar)
        onCreate(calendar.date(byAdding: .hour, value: hour, to: base) ?? base)
    }
}

/// Cuadrícula estática. `Equatable` evita redibujarla si solo cambian los eventos.
private struct GridCanvas: View, Equatable {
    let hours: Int
    let startHour: Int
    let todayIndex: Int?
    let line: Color
    let today: Color
    let label: Color
    let timeColumnWidth: CGFloat
    let hourHeight: CGFloat

    var body: some View {
        Canvas { context, size in
            let dayWidth = (size.width - timeColumnWidth) / 7
            if let todayIndex {
                let rect = CGRect(x: timeColumnWidth + CGFloat(todayIndex) * dayWidth, y: 0,
                                  width: dayWidth, height: size.height)
                context.fill(Path(rect), with: .color(today))
            }

            var path = Path()
            for hour in 1..<max(hours, 1) {
                let y = CGFloat(hour) * hourHeight
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            for day in 0..<7 {
                let x = timeColumnWidth + CGFloat(day) * dayWidth
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
            context.stroke(path, with: .color(line), lineWidth: 1)

            for hour in 0..<hours {
                let text = Text(SpanishFormat.hourLabel(startHour + hour))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(label)
                context.draw(text, at: CGPoint(x: timeColumnWidth / 2, y: CGFloat(hour) * hourHeight + 14))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Bloque de una actividad dentro del horario.
struct EventBlock: View {
    let event: CalendarEvent
    let timeText: String
    let height: CGFloat
    @Environment(\.theme) private var theme

    var body: some View {
        let palette = theme.palette(event.kind)
        let roomy = height >= 52
        VStack(alignment: .leading, spacing: 2) {
            if event.kind == .task || event.kind == .gym {
                Image(systemName: event.kind.symbolName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(palette.accent)
            }
            Text(event.title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(roomy ? 3 : 1)
                .minimumScaleFactor(0.8)
            if roomy {
                Text(timeText)
                    .font(.system(size: 9))
                    .foregroundStyle(theme.textPrimary.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if roomy, event.dueDate != nil {
                Text("(Entrega)")
                    .font(.system(size: 8.5))
                    .foregroundStyle(palette.accent)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if event.isCompleted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, theme.checkColor(for: event.kind))
                    .padding(3)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.title), \(timeText)\(event.isCompleted ? ", completada" : "")")
        .accessibilityAddTraits(.isButton)
    }
}
