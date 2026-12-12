// GENERATED from design-system/tokens.json by design-system/build-tokens.mjs. Do not edit; run `npm run tokens`.

import SwiftUI

extension AthlyTheme {
    enum Color {
        static let bg = SwiftUI.Color(hex: "#060810")
        static let bgAlt = SwiftUI.Color(hex: "#0B0F1C")
        static let surface = SwiftUI.Color(hex: "#0F1624")
        static let card = SwiftUI.Color(hex: "#141E30")
        static let card2 = SwiftUI.Color(hex: "#1A2540")
        static let primary = SwiftUI.Color(hex: "#0EA5E9")
        static let primarySoft = SwiftUI.Color(hex: "#0EA5E9").opacity(0.1)
        static let primaryB = SwiftUI.Color(hex: "#0EA5E9").opacity(0.28)
        static let primaryInk = SwiftUI.Color(hex: "#38BDF8")
        static let violet = SwiftUI.Color(hex: "#7C3AED")
        static let violetText = SwiftUI.Color(hex: "#B79CFF")
        static let violetSoft = SwiftUI.Color(hex: "#7C3AED").opacity(0.12)
        static let violetB = SwiftUI.Color(hex: "#7C3AED").opacity(0.45)
        static let text1 = SwiftUI.Color(hex: "#EEF2FF")
        static let text2 = SwiftUI.Color(hex: "#A3B1C6")
        static let text3 = SwiftUI.Color(hex: "#8593A8")
        static let border = SwiftUI.Color(hex: "#FFFFFF").opacity(0.07)
        static let borderMid = SwiftUI.Color(hex: "#FFFFFF").opacity(0.12)
        static let success = SwiftUI.Color(hex: "#10B981")
        static let successSoft = SwiftUI.Color(hex: "#10B981").opacity(0.12)
        static let successB = SwiftUI.Color(hex: "#10B981").opacity(0.25)
        static let warn = SwiftUI.Color(hex: "#F59E0B")
        static let warnSoft = SwiftUI.Color(hex: "#F59E0B").opacity(0.12)
        static let danger = SwiftUI.Color(hex: "#EF4444")
        static let dangerSoft = SwiftUI.Color(hex: "#EF4444").opacity(0.14)
        static let dangerB = SwiftUI.Color(hex: "#EF4444").opacity(0.25)
        static let dangerInk = SwiftUI.Color(hex: "#F87171")
        static let dangerText = SwiftUI.Color(hex: "#FECACA")
        static let onGrad = SwiftUI.Color(hex: "#FFFFFF")
        static let gradVeil = SwiftUI.Color(hex: "#060810").opacity(0.28)
    }

    enum Gradient {
        /// CSS `--grad`: 135°, top-leading → bottom-trailing.
        static let grad = LinearGradient(
            colors: [Color.primary, Color.violet],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    enum FontFamily {
        static let font = "Space Grotesk"
        static let mono = "JetBrains Mono"
    }

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 20
        static let pill: CGFloat = 9999
    }

    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 24
        static let s6: CGFloat = 32
        static let s7: CGFloat = 48
        static let s8: CGFloat = 64
        static let s9: CGFloat = 96
        static let s10: CGFloat = 128
    }

    enum Motion {
        /// CSS `--ease-out`: cubic-bezier(0.16, 1, 0.3, 1).
        static func easeOut(_ duration: Double) -> Animation {
            .timingCurve(0.16, 1, 0.3, 1, duration: duration)
        }
        /// CSS `--ease-in`: cubic-bezier(0.7, 0, 0.84, 0).
        static func easeIn(_ duration: Double) -> Animation {
            .timingCurve(0.7, 0, 0.84, 0, duration: duration)
        }
        static let dFast: Double = 0.18
        static let dMed: Double = 0.28
        static let dSlow: Double = 0.4
    }
}
