import AuthenticationServices
import SwiftUI

/// Inicio de sesión: Apple (obligatorio en la App Store cuando hay otro proveedor) y Microsoft.
struct LoginView: View {
    @Environment(SessionModel.self) private var session
    @Environment(\.theme) private var theme
    @State private var appleNonce = ""

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 14) {
                Image(systemName: "calendar")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .background(theme.accent.gradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                Text("MyCalendar")
                    .font(.largeTitle.bold())
                    .foregroundStyle(theme.textPrimary)
                Text("Organiza tu semana, tus entregas y tu progreso.")
                    .font(.body)
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()

            VStack(spacing: 12) {
                SignInWithAppleButton(.continue) { request in
                    appleNonce = Nonce.random()
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = Nonce.sha256Hex(appleNonce)
                } onCompletion: { result in
                    handleApple(result)
                }
                .signInWithAppleButtonStyle(.black)
                .frame(height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button {
                    Task { await session.signInWithMicrosoft() }
                } label: {
                    HStack(spacing: 10) {
                        MicrosoftLogo().frame(width: 18, height: 18)
                        Text("Continuar con Microsoft")
                            .font(.system(size: 19, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color(hex: 0x1F1F1F))
                    .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0x8C8C8C), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)

                Button("Probar sin cuenta") { session.useLocalMode() }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(theme.accent)
                    .padding(.top, 4)
            }
            .disabled(session.isWorking)
            .overlay {
                if session.isWorking { ProgressView().controlSize(.large) }
            }

            if let error = session.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(theme.urgent)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
        .background { ThemeBackground() }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let idToken = String(data: tokenData, encoding: .utf8)
            else {
                session.errorMessage = "Apple no devolvió un token válido."
                return
            }
            let name = credential.fullName.flatMap { components in
                PersonNameComponentsFormatter.localizedString(from: components, style: .default)
            }
            let nonce = appleNonce
            Task { await session.signInWithApple(idToken: idToken, nonce: nonce, displayName: name?.isEmpty == false ? name : nil) }
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                session.errorMessage = error.localizedDescription
            }
        }
    }
}

/// Logo de Microsoft (cuatro cuadros), dibujado sin imágenes.
private struct MicrosoftLogo: View {
    var body: some View {
        Grid(horizontalSpacing: 1.5, verticalSpacing: 1.5) {
            GridRow {
                Color(hex: 0xF25022)
                Color(hex: 0x7FBA00)
            }
            GridRow {
                Color(hex: 0x00A4EF)
                Color(hex: 0xFFB900)
            }
        }
        .accessibilityHidden(true)
    }
}
