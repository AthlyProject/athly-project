import SwiftUI

/// Passo 2 do fluxo de "esqueci minha senha": confirma o código de 6 dígitos enviado por email
/// antes de avançar para a tela de nova senha (`ResetPasswordView`).
struct VerifyResetCodeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var flow: AuthFlow
    @Environment(\.dismiss) private var dismiss

    let email: String

    private static let codeLength = 6
    private static let resendInterval = 30

    @State private var code = ""
    @State private var isInvalid = false
    @State private var shakes: CGFloat = 0
    @State private var resendLeft = Self.resendInterval
    @State private var resendCycle = 0
    @FocusState private var codeFocused: Bool

    var body: some View {
        OBScaffold {
            OBTopBar(onBack: { dismiss() })
        } content: {
            OBHeader(
                title: Text("Digite o código"),
                subtitle: Text("Enviamos um código para ") + Text(email).foregroundColor(OB.C.text).fontWeight(.semibold)
            )

            otpBoxes

            if isInvalid, let message = authViewModel.errorMessage {
                OBFieldError(message: message).padding(.top, 12)
            }

            OBAltLine(
                prompt: Text("Não recebeu?"),
                action: resendLeft > 0
                    ? Text("Reenviar em 0:\(String(format: "%02d", resendLeft))")
                    : Text("Reenviar código"),
                onTap: resend
            )
            .disabled(resendLeft > 0 || authViewModel.isLoading)
            .padding(.top, 16)
        } footer: {
            OBPrimaryButton("Continuar", isLoading: authViewModel.isLoading, action: submit)
                .disabled(code.count != Self.codeLength)
        }
        .task(id: resendCycle) {
            resendLeft = Self.resendInterval
            while resendLeft > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { return }
                resendLeft -= 1
            }
        }
        .onAppear {
            authViewModel.errorMessage = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { codeFocused = true }
        }
        .onDisappear { authViewModel.errorMessage = nil }
    }

    // MARK: - OTP

    private var otpBoxes: some View {
        ZStack {
            // Campo real (invisível): teclado numérico, colar e preenchimento automático do código.
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($codeFocused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(height: 60)
                .opacity(0.02)
                .accessibilityLabel(Text("Código de 6 dígitos"))
                .onChange(of: code) { newValue in
                    let digits = String(newValue.filter(\.isNumber).prefix(Self.codeLength))
                    if digits != newValue { code = digits; return }
                    if !digits.isEmpty {
                        isInvalid = false
                        authViewModel.errorMessage = nil
                    }
                    if digits.count == Self.codeLength { submit() }
                }

            HStack(spacing: 8) {
                ForEach(0..<Self.codeLength, id: \.self) { index in
                    digitBox(at: index)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .onTapGesture { codeFocused = true }
        .modifier(OBShakeEffect(animatableData: shakes))
    }

    private func digitBox(at index: Int) -> some View {
        let chars = Array(code)
        let digit = index < chars.count ? String(chars[index]) : ""
        let isActive = codeFocused && index == min(chars.count, Self.codeLength - 1)
        return Text(digit)
            .font(OB.mono(26, .bold))
            .foregroundStyle(OB.C.text)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .obControl(focused: isActive, invalid: isInvalid)
    }

    // MARK: - Actions

    private func submit() {
        guard code.count == Self.codeLength, !authViewModel.isLoading else { return }
        let submitted = code
        Task {
            if await authViewModel.verifyResetCode(email: email, code: submitted) {
                flow.push(.reset(email: email, code: submitted))
            } else {
                OB.haptic(.error)
                isInvalid = true
                code = ""
                withAnimation(.easeOut(duration: 0.32)) { shakes += 1 }
                codeFocused = true
            }
        }
    }

    private func resend() {
        Task {
            guard await authViewModel.requestPasswordReset(email: email) else { return }
            resendCycle += 1
            flow.showToast(String(localized: "Novo código enviado para \(email)"))
        }
    }
}
