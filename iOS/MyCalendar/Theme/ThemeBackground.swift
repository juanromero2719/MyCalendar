import SwiftUI

/// Fondo de pantalla del tema. En Pink agrega manchas decorativas suaves; se
/// rasteriza una sola vez (`drawingGroup`) para que no cueste nada al hacer scroll.
struct ThemeBackground: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            theme.background
            if theme.kind == .pink {
                GeometryReader { proxy in
                    let size = proxy.size
                    Circle()
                        .fill(Color(hex: 0xF8D3E2, opacity: 0.55))
                        .frame(width: 300, height: 300)
                        .position(x: -30, y: 40)
                    Circle()
                        .fill(Color(hex: 0xF6CFE0, opacity: 0.45))
                        .frame(width: 220, height: 220)
                        .position(x: size.width + 40, y: 150)
                    Circle()
                        .fill(Color(hex: 0xF8D3E2, opacity: 0.5))
                        .frame(width: 260, height: 260)
                        .position(x: size.width + 30, y: size.height + 20)
                }
                .drawingGroup()
            }
        }
        .ignoresSafeArea()
    }
}

/// Corazón dibujado a mano del mockup Pink.
struct HeartDoodle: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 6) {
            sparks(mirrored: true)
            Image(systemName: "heart")
                .font(.system(size: 30, weight: .medium))
                .rotationEffect(.degrees(-8))
            sparks(mirrored: false)
        }
        .foregroundStyle(theme.accent.opacity(0.85))
        .accessibilityHidden(true)
    }

    private func sparks(mirrored: Bool) -> some View {
        VStack(spacing: 5) {
            Capsule().frame(width: 10, height: 2.5).rotationEffect(.degrees(mirrored ? 25 : -25))
            Capsule().frame(width: 12, height: 2.5)
            Capsule().frame(width: 10, height: 2.5).rotationEffect(.degrees(mirrored ? -25 : 25))
        }
    }
}
