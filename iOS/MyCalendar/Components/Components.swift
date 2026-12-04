import CalendarCore
import SwiftUI

/// Barra de progreso en cápsula, como en los mockups.
struct ProgressBar: View {
    let fraction: Double
    var height: CGFloat = 10
    @Environment(\.theme) private var theme

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.track)
                Capsule()
                    .fill(theme.accent)
                    .frame(width: fraction <= 0 ? 0 : max(height, proxy.size.width * CGFloat(min(fraction, 1))))
            }
        }
        .frame(height: height)
        .animation(.snappy(duration: 0.35), value: fraction)
        .accessibilityElement()
        .accessibilityLabel("Progreso")
        .accessibilityValue("\(Int((fraction * 100).rounded())) por ciento")
    }
}

/// Tarjeta blanca redondeada con sombra suave.
struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(theme.kind == .pink ? 0.03 : 0.05), radius: 10, y: 3)
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

/// Botón cuadrado redondeado del encabezado (campana y +).
struct HeaderIconButton: View {
    let systemImage: String
    let label: String
    var filled = false
    var showsDot = false
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(filled ? theme.accent : theme.textPrimary)
                .frame(width: 54, height: 54)
                .background(filled ? theme.accentSoft : theme.card,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if showsDot {
                        Circle().fill(theme.urgent).frame(width: 10, height: 10).offset(x: -13, y: 12)
                    }
                }
                .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Ícono de actividad dentro de un círculo de color.
struct KindIcon: View {
    let kind: EventKind
    var size: CGFloat = 36
    var urgent = false
    @Environment(\.theme) private var theme

    var body: some View {
        let palette = theme.palette(kind)
        Group {
            if urgent {
                Image(systemName: "exclamationmark")
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(theme.urgent, in: Circle())
            } else {
                Image(systemName: kind.symbolName)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(palette.accent)
                    .frame(width: size, height: size)
                    .background(palette.fill, in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

/// Etiqueta "En 1 día" / "Hoy".
struct BadgeCapsule: View {
    let text: String
    var urgent = false
    @Environment(\.theme) private var theme

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(urgent ? theme.urgent : theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(urgent ? theme.urgentSoft : theme.neutralBadge, in: Capsule())
    }
}

/// Encabezado de pantalla con título grande (mismo estilo que "Mi Semana").
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
                if let subtitle {
                    Text(subtitle).font(.title3).foregroundStyle(theme.textSecondary)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Envoltorio para presentar una actividad en `.sheet(item:)`.
struct EventRef: Identifiable, Hashable {
    let id: UUID
}
