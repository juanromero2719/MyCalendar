import Foundation

/// Datos de ejemplo (los de los mockups) para el modo sin cuenta y las vistas previas de SwiftUI.
public enum SampleData {
    public static func events(for week: Week, calendar: Calendar) -> [CalendarEvent] {
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let base = week.day(day, calendar: calendar)
            return calendar.date(byAdding: .minute, value: hour * 60 + minute, to: base) ?? base
        }
        return [
            CalendarEvent(title: "Clase de Matemáticas", kind: .lecture, start: at(0, 8), end: at(0, 9), isCompleted: true),
            CalendarEvent(title: "Trabajo Remoto", kind: .work, start: at(0, 10), end: at(0, 11), isCompleted: true),
            CalendarEvent(title: "Gym", kind: .gym, start: at(0, 13), end: at(0, 14), isCompleted: true, reminderMinutes: 30),
            CalendarEvent(title: "Clase de Inglés", kind: .lecture, start: at(2, 8), end: at(2, 9), isCompleted: true),
            CalendarEvent(title: "Tarea de Programación", kind: .task, start: at(3, 10), end: at(3, 12),
                          dueDate: at(4, 23, 59), reminderMinutes: 1440),
            CalendarEvent(title: "Clase de Bases de Datos", kind: .lecture, start: at(4, 8), end: at(4, 9), isCompleted: true),
            CalendarEvent(title: "Estudiar IA", kind: .study, start: at(5, 10), end: at(5, 11, 30), isCompleted: true,
                          reminderMinutes: 15),
            CalendarEvent(title: "Sesión de Gym", kind: .gym, start: at(5, 13), end: at(5, 14), isCompleted: true),
            CalendarEvent(title: "Lectura", kind: .personal, start: at(5, 18), end: at(5, 19)),
            CalendarEvent(title: "Proyecto Final", kind: .project, start: at(6, 14), end: at(6, 16),
                          dueDate: at(6, 23, 59), reminderMinutes: 60),
        ]
    }
}
