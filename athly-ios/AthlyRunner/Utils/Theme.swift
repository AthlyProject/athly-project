import SwiftUI

// MARK: - AthlyTheme
//
// Tokens (Color, Gradient.grad, Radius, Space, Motion, FontFamily) are generated into
// DesignTokens.swift from design-system/tokens.json, the same source as the landing pages'
// CSS. Names mirror the CSS custom properties (--text-2 → Color.text2, --r-md → Radius.md).
// This file holds what CSS expresses as component rules: type roles, layout constants and the
// card modifiers.

enum AthlyTheme {
    /// Space Grotesk for words, JetBrains Mono for every metric, timer and label (landing `.label`).
    enum Typography {
        /// Titles: weight 600, as the landing's `.title` / h1.
        static func heading(_ size: CGFloat) -> Font {
            .custom("SpaceGrotesk-SemiBold", size: size)
        }

        static func semibold(_ size: CGFloat) -> Font {
            .custom("SpaceGrotesk-SemiBold", size: size)
        }

        static func medium(_ size: CGFloat) -> Font {
            .custom("SpaceGrotesk-Medium", size: size)
        }

        static func body(_ size: CGFloat = 16) -> Font {
            .custom("SpaceGrotesk-Regular", size: size)
        }

        /// Landing `.label`: JetBrains Mono 700, 12 px. Pair with `.athlyLabelStyle()` for the caps and tracking.
        static func label() -> Font {
            .custom("JetBrainsMono-Bold", size: 12)
        }

        static func mono(_ size: CGFloat) -> Font {
            .custom("JetBrainsMono-SemiBold", size: size)
        }
    }

    enum Layout {
        static let floatingTabBarBottomPadding:   CGFloat = 12
        static let floatingTabBarTopClearance:     CGFloat = 64
        static let tabBarContentBottomClearance:   CGFloat = 136
        static let fullScreenBottomActionPadding:  CGFloat = 48
    }
}

// MARK: - Color(hex:) Extension

extension SwiftUI.Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:  (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:  (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:  (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default: (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Cards
// Landing v2: flat surfaces. A card is `--surface` with a 1 px `--border-mid` hairline and `--r-lg`
// corners, no gradient and no shadow. The highlighted variant swaps the hairline for `--primary`
// (landing selected state); the insight card is the violet callout (`.verdict`).

struct AthlyCardModifier: ViewModifier {
    var glow: Bool = false

    func body(content: Content) -> some View {
        content
            .background(glow ? AthlyTheme.Color.primarySoft : .clear)
            .background(AthlyTheme.Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                    .stroke(glow ? AthlyTheme.Color.primary : AthlyTheme.Color.borderMid, lineWidth: 1)
            )
    }
}

struct AthlyInsightCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(AthlyTheme.Color.violetSoft)
            .background(AthlyTheme.Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AthlyTheme.Radius.lg, style: .continuous)
                    .stroke(AthlyTheme.Color.violetB, lineWidth: 1)
            )
    }
}

/// Landing `.label`: mono caps, 0.12em tracking, `--primary`.
struct AthlyLabelStyle: ViewModifier {
    var color: Color = AthlyTheme.Color.primary

    func body(content: Content) -> some View {
        content
            .font(AthlyTheme.Typography.label())
            .tracking(12 * 0.12)
            .textCase(.uppercase)
            .foregroundStyle(color)
    }
}

/// Vertical-only `ScrollView` for feeds. SwiftUI can propose a fractional width (390.333 pt on a
/// 390 pt iPhone 17e) that UIKit rounds down for the scroll view's bounds; content that 1/3 pt wider
/// makes a vertical feed pan and rubber-band sideways. The content is laid out at the width the
/// GeometryReader reports on every layout pass, rounded down — never a stored value, which goes stale
/// in tabs that are laid out off-screen — and horizontal bounce is off whenever it fits.
/// Tab-bar clearance is applied to the inner ScrollView so content still scrolls under the bar.
struct AthlyVerticalScrollView<Content: View>: View {
    private let showsIndicators: Bool
    private let tabBarClearance: Bool
    private let content: Content

    init(showsIndicators: Bool = true, tabBarClearance: Bool = false, @ViewBuilder content: () -> Content) {
        self.showsIndicators = showsIndicators
        self.tabBarClearance = tabBarClearance
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            let scroll = ScrollView(.vertical, showsIndicators: showsIndicators) {
                content.frame(width: floor(proxy.size.width))
            }
            .scrollContentBackground(.hidden)
            .modifier(HorizontalBounceOnlyWhenNeeded())

            if tabBarClearance {
                scroll.athlyTabBarContentClearance()
            } else {
                scroll
            }
        }
    }
}

private struct HorizontalBounceOnlyWhenNeeded: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content.scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        } else {
            content
        }
    }
}

struct AthlyTabBarContentClearanceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            SwiftUI.Color.clear
                .frame(height: AthlyTheme.Layout.tabBarContentBottomClearance)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    func athlyCard(glow: Bool = false) -> some View {
        modifier(AthlyCardModifier(glow: glow))
    }

    func athlyInsightCard() -> some View {
        modifier(AthlyInsightCardModifier())
    }

    func athlyLabelStyle(color: Color = AthlyTheme.Color.primary) -> some View {
        modifier(AthlyLabelStyle(color: color))
    }

    func athlyTabBarContentClearance() -> some View {
        modifier(AthlyTabBarContentClearanceModifier())
    }
}
