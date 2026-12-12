import SwiftUI

// Buttons follow the landing pages' `.btn` rules (athly-frontend/src/styles/v2.css):
// 48 pt minimum height, `--r-md` corners, Space Grotesk 600, a 0.98 press scale on `--ease-out`,
// and no glow. Colors come from the shared tokens (DesignTokens.swift).

private struct AthlyButtonChrome<Background: View>: View {
    let configuration: ButtonStyleConfiguration
    let foreground: Color
    let stroke: Color
    @ViewBuilder let background: () -> Background

    var body: some View {
        configuration.label
            .font(AthlyTheme.Typography.semibold(16))
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, AthlyTheme.Space.s5)
            .foregroundStyle(foreground)
            .background(background())
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.md, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(AthlyTheme.Motion.easeOut(AthlyTheme.Motion.dFast), value: configuration.isPressed)
    }
}

// MARK: - Primary (`.btn--primary`: gradient under a 22% `--bg` veil; white label ≈4.3:1 at the lightest point)

struct AthlyPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        AthlyButtonChrome(configuration: configuration, foreground: AthlyTheme.Color.onGrad, stroke: .clear) {
            ZStack {
                AthlyTheme.Gradient.grad
                AthlyTheme.Color.gradVeil
            }
        }
    }
}

/// Same as `AthlyPrimaryButtonStyle`; kept so existing call sites read as before.
typealias AthlyGradientButtonStyle = AthlyPrimaryButtonStyle

// MARK: - Secondary (`.btn--secondary`: primary-soft fill + primary-b border)

struct AthlySecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        AthlyButtonChrome(configuration: configuration, foreground: AthlyTheme.Color.primary, stroke: AthlyTheme.Color.primaryB) {
            AthlyTheme.Color.primary.opacity(configuration.isPressed ? 0.16 : 0.10)
        }
    }
}

// MARK: - Ghost (`.btn--ghost`: transparent + border-mid, text-1; pressed takes the hover state)

struct AthlyGhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        AthlyButtonChrome(
            configuration: configuration,
            foreground: AthlyTheme.Color.text1,
            stroke: configuration.isPressed ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid
        ) {
            configuration.isPressed ? AthlyTheme.Color.primarySoft : Color.clear
        }
    }
}

// MARK: - Danger

struct AthlyDangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        AthlyButtonChrome(configuration: configuration, foreground: AthlyTheme.Color.dangerInk, stroke: AthlyTheme.Color.dangerB) {
            AthlyTheme.Color.dangerSoft
        }
    }
}
