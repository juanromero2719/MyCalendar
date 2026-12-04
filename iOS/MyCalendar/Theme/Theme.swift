import CalendarCore
import SwiftUI

/// Colores de un tipo de actividad dentro de un tema.
struct EventPalette: Equatable, Sendable {
    let fill: Color
    let accent: Color
}

/// Tema visual completo. Son valores estáticos y constantes: cambiar de tema solo
/// reemplaza este struct en el entorno, sin recalcular nada más.
struct Theme: Equatable, Sendable {
    let kind: ThemeKind
    let accent: Color
    let accentSoft: Color
    let background: Color
    let card: Color
    let gridLine: Color
    let todayColumn: Color
    let textPrimary: Color
    let textSecondary: Color
    let success: Color
    let track: Color
    let urgent: Color
    let urgentSoft: Color
    let neutralBadge: Color
    /// Gráficos: par validado con el validador de dataviz (CVD y contraste).
    let chartCompleted: Color
    let chartPending: Color
    /// En Pink los checks usan el color de la actividad; en Default, verde.
    let checkUsesPalette: Bool
    let palettes: [EventKind: EventPalette]

    func palette(_ kind: EventKind) -> EventPalette {
        palettes[kind] ?? EventPalette(fill: track, accent: accent)
    }

    func checkColor(for kind: EventKind) -> Color {
        checkUsesPalette ? palette(kind).accent : success
    }

    static func of(_ kind: ThemeKind) -> Theme {
        switch kind {
        case .standard: .standard
        case .pink: .pink
        }
    }

    static let standard: Theme = {
        let blue = EventPalette(fill: Color(hex: 0xD7E6FC), accent: Color(hex: 0x2F6FEB))
        let green = EventPalette(fill: Color(hex: 0xDDF3E3), accent: Color(hex: 0x2E9E5B))
        return Theme(
            kind: .standard,
            accent: Color(hex: 0x2F6FEB),
            accentSoft: Color(hex: 0xE4ECFD),
            background: Color(hex: 0xF4F6FA),
            card: .white,
            gridLine: Color(hex: 0xE8EBF0),
            todayColumn: Color(hex: 0xE6EEFD),
            textPrimary: Color(hex: 0x111827),
            textSecondary: Color(hex: 0x6B7280),
            success: Color(hex: 0x2E9E5B),
            track: Color(hex: 0xE5E7EB),
            urgent: Color(hex: 0xE5484D),
            urgentSoft: Color(hex: 0xFDE2E3),
            neutralBadge: Color(hex: 0xEEF0F3),
            chartCompleted: Color(hex: 0x2F6FEB),
            chartPending: Color(hex: 0xF47230),
            checkUsesPalette: false,
            palettes: [
                .lecture: blue,
                .project: blue,
                .work: green,
                .study: green,
                .gym: EventPalette(fill: Color(hex: 0xE9E0FA), accent: Color(hex: 0x7C5CD6)),
                .task: EventPalette(fill: Color(hex: 0xFAD9DC), accent: Color(hex: 0xE5484D)),
                .personal: EventPalette(fill: Color(hex: 0xFDEBD2), accent: Color(hex: 0xD9822B)),
            ]
        )
    }()

    static let pink: Theme = {
        let rose = EventPalette(fill: Color(hex: 0xF9D5E3), accent: Color(hex: 0xE36A9D))
        let lavender = EventPalette(fill: Color(hex: 0xEDDFF5), accent: Color(hex: 0xA67BCB))
        return Theme(
            kind: .pink,
            accent: Color(hex: 0xE36A9D),
            accentSoft: Color(hex: 0xF9DDE9),
            background: Color(hex: 0xFCEEF3),
            card: Color(hex: 0xFFF8FB),
            gridLine: Color(hex: 0xF4DCE6),
            todayColumn: Color(hex: 0xF9DCE8),
            textPrimary: Color(hex: 0x2B1A22),
            textSecondary: Color(hex: 0x8C6F7C),
            success: Color(hex: 0xE36A9D),
            track: Color(hex: 0xF5E1EA),
            urgent: Color(hex: 0xE0578F),
            urgentSoft: Color(hex: 0xFBDCE8),
            neutralBadge: Color(hex: 0xF8E8EF),
            chartCompleted: Color(hex: 0xD9488A),
            chartPending: Color(hex: 0x6A4CE2),
            checkUsesPalette: true,
            palettes: [
                .lecture: rose,
                .task: rose,
                .project: rose,
                .work: lavender,
                .study: lavender,
                .gym: lavender,
                .personal: EventPalette(fill: Color(hex: 0xFBE3EA), accent: Color(hex: 0xD9708F)),
            ]
        )
    }()
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue: Theme = .standard
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}
