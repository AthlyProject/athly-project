---
name: Athly
description: AI running plans that follow the runner, on a deep night-blue canvas. One system for the iOS app and the landing pages.
colors:
  bg: "#060810"
  bg-alt: "#0B0F1C"
  surface: "#0F1624"
  card: "#141E30"
  card-2: "#1A2540"
  primary: "#0EA5E9"
  primary-ink: "#38BDF8"
  violet: "#7C3AED"
  violet-text: "#B79CFF"
  text-1: "#EEF2FF"
  text-2: "#A3B1C6"
  text-3: "#8593A8"
  success: "#10B981"
  warn: "#F59E0B"
  danger: "#EF4444"
  danger-ink: "#F87171"
  danger-text: "#FECACA"
typography:
  display:
    fontFamily: "Space Grotesk"
    fontSize: "28px"
    fontWeight: 600
    letterSpacing: "-0.025em"
  headline:
    fontFamily: "Space Grotesk"
    fontSize: "22px"
    fontWeight: 600
  title:
    fontFamily: "Space Grotesk"
    fontSize: "16px"
    fontWeight: 600
  body:
    fontFamily: "Space Grotesk"
    fontSize: "15px"
    fontWeight: 400
  label:
    fontFamily: "JetBrains Mono"
    fontSize: "12px"
    fontWeight: 700
    letterSpacing: "0.12em"
  metric:
    fontFamily: "JetBrains Mono"
    fontSize: "22px"
    fontWeight: 600
rounded:
  sm: "8px"
  md: "12px"
  lg: "20px"
  pill: "9999px"
spacing:
  s-1: "4px"
  s-2: "8px"
  s-3: "12px"
  s-4: "16px"
  s-5: "24px"
  s-6: "32px"
  s-7: "48px"
  s-8: "64px"
  s-9: "96px"
  s-10: "128px"
components:
  button-primary:
    textColor: "#FFFFFF"
    typography: "{typography.title}"
    rounded: "{rounded.md}"
    height: "48px"
  button-secondary:
    textColor: "{colors.primary}"
    rounded: "{rounded.md}"
    height: "48px"
  button-ghost:
    textColor: "{colors.text-1}"
    rounded: "{rounded.md}"
    height: "48px"
  card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.lg}"
    padding: "16px"
  badge:
    textColor: "{colors.primary}"
    rounded: "{rounded.pill}"
    height: "28px"
    padding: "0 12px"
  input:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.text-1}"
    rounded: "{rounded.md}"
    height: "52px"
---

# Design System: Athly

## Overview

**Creative North Star: "The Night Run"**

Athly looks like an early run before sunrise. The canvas is a deep night blue that is almost black, and one sky-blue signal lights the next thing to do. Everything else stays quiet, so the runner's plan, pace and progress read at a glance, before or after a run, often outdoors and often tired.

The system is calm and confident, and flat. Surfaces are navy layers separated by 1px hairlines, with no shadows and no glow. Space Grotesk carries the words, and JetBrains Mono carries every number and small label, which gives the interface a measured, instrument-like voice. The sky-to-violet gradient is the one expressive gesture.

**One system, two platforms.** The tokens live in `design-system/tokens.json`. `npm run tokens` (repo root) generates `athly-frontend/src/styles/ds-tokens.css` for the landing pages and `athly-ios/AthlyRunner/Utils/DesignTokens.swift` for the app. Never edit the generated files. `npm run tokens:check` fails when they are out of date. Swift names are the CSS names in camelCase: `--text-2` is `AthlyTheme.Color.text2`, `--r-md` is `AthlyTheme.Radius.md` and `--s-4` is `AthlyTheme.Space.s4`. Component rules mirror the landing CSS (`athly-frontend/src/styles/v2.css`). On iOS they live in `athly-ios/AthlyRunner/Utils/Theme.swift` and `Utils/ButtonStyles.swift`, and the onboarding kit (`Views/Auth/OnboardingKit.swift`) only aliases the shared tokens.

**Key Characteristics:**
- Dark only: `bg` #060810 with `surface`, `card` and `card-2` above it.
- One signal color: sky `primary` #0EA5E9 marks the current action, selection and progress.
- Violet for AI: insight callouts use the violet tint, and the gradient joins sky and violet.
- Space Grotesk for words, JetBrains Mono for metrics, badges and labels.
- Flat: 1px hairlines, corners of 8, 12 and 20, no shadows and no glow.

## Colors

A cold, nocturnal palette. Navy neutrals carry the screen, and saturated color is rationed to meaning.

### Primary
- **Sky** (`primary`, #0EA5E9): primary actions, selected states, the active tab, scheduled workouts, focus and progress. `primary-soft` (10%) is the selected fill and `primary-b` (28%) is the tinted border.
- **Sky Ink** (`primary-ink`, #38BDF8): text links and small icons, where #0EA5E9 reads too dim.

### Secondary
- **Violet** (`violet`, #7C3AED): the gradient's second stop and AI-related marks, never text (2.9–3.5:1). `violet-text` (#B79CFF) is for violet text and icons, `violet-soft` (12%) is the insight fill and `violet-b` (45%) is the insight border.

### Neutral
- **Night** (`bg`, #060810): the app and page background. `bg-alt` (#0B0F1C) is for alternating bands.
- **Surface** (`surface`, #0F1624): cards, inputs and option rows.
- **Card** (`card`, #141E30) and **Card 2** (`card-2`, #1A2540): tiles nested inside a surface, raised elements, toasts and disabled button fills.
- **Text 1** (#EEF2FF): primary text.
- **Text 2** (#A3B1C6): secondary text.
- **Text 3** (#8593A8): tertiary text, placeholders and inactive tabs. It is readable on `bg`.
- **Hairlines:** `border` (white at 7%) and `border-mid` (white at 12%).

### Semantic
- **Success** (#10B981): done. Used with `success-soft` and `success-b`.
- **Warn** (#F59E0B): partial. Used with `warn-soft`.
- **Danger** (#EF4444): fills, borders and icons for skipped, errors and destructive actions, with `danger-soft` and `danger-b`. Never text: #EF4444 drops to 4.4:1 on `card` and 4.2:1 on its own tint.
- **Danger Ink** (#F87171): all red text (error messages, "Pulado", destructive buttons), at 5.3:1 or more on every surface and tint. `danger-text` (#FECACA) is for body text inside an error banner.

### Named Rules
**The One Signal Rule.** Sky blue marks what the runner should look at or tap next. If two things on a screen compete in sky blue, one of them is wrong.

**The Gradient Budget Rule.** `--grad` (135°, sky to violet) is for the primary button and, on the landing pages, at most two headline phrases. Counters, clocks, bars and progress use solid `primary`.

## Typography

- **Words:** Space Grotesk (bundled on iOS; Regular, Medium, SemiBold, Bold).
- **Numbers and labels:** JetBrains Mono (Regular, Medium, SemiBold, Bold).
- **System font:** only inside native controls (Sign in with Apple, the date picker, keyboards).

### Hierarchy
- **Display / Headline** (600, 22 to 30 pt, letter spacing -0.025em at large sizes): screen and section titles. `Typography.heading` uses SemiBold.
- **Title** (600, 15 to 17 pt): row titles and button labels (16 pt).
- **Body** (400, 13 to 15 pt): descriptions and supporting text.
- **Label** (JetBrains Mono 700, 12 pt, uppercase, 0.12em tracking, `primary` by default): use `.athlyLabelStyle()` on iOS and `.label` on the web. It names a group of values or a metric. It never sits above a heading.
- **Metric** (JetBrains Mono 600, 9 to 44 pt): pace, distance, time, heart rate and codes.

### Named Rules
**The Numbers Are Measured Rule.** Every value a runner compares is set in JetBrains Mono, so digits never jump.

## Layout

- **Spacing:** use the `s-1` to `s-10` scale (4 to 128). On iOS the common steps are `Space.s4` (16), `s5` (24) and `s6` (32). App screens use 16 to 20 pt horizontal padding.
- **Tab bar:** the app uses a floating tab bar. Scrollable content reserves 136 pt of bottom clearance (`athlyTabBarContentClearance()`).
- **Onboarding screens:** a top bar, a scrolling content column and a footer pinned to the safe area holding the primary action.

## Elevation & Depth

Flat. Depth comes only from tone (`bg` → `surface` → `card` → `card-2`) and 1px hairlines. No component uses shadows or glow. The only exceptions are elements over a photo or the camera (the workout watermark and toasts), where a dark shadow keeps text legible.

### Named Rules
**The No Glow Rule.** No colored halo on any element. Emphasis comes from the sky border or fill of the selected state, never from light.

## Shapes

- **Corners:** continuous rounded rectangles. 8 (`sm`) for small tiles and chips, 12 (`md`) for buttons, inputs and option rows, 20 (`lg`) for cards and sheets, and pill for badges.
- **Borders:** always 1px. Use `border-mid` on neutral surfaces, `primary` on selected ones and `violet-b` on insight callouts.

## Components

### Buttons (`.btn` / `ButtonStyles.swift`)
- **Shared:** 48 pt minimum height, `md` corners, Space Grotesk 600 16. When pressed they scale to 0.98 on `--ease-out` over 180 ms.
- **Primary:** `--grad` under a 28% `bg` veil (`grad-veil`), with a white label at 4.8:1 at the gradient's lightest point (AA; measured live in design-system/athly-design-system.html). On the web, hover keeps the veil and lifts the button by 1px. No shadow. `AthlyGradientButtonStyle` is an alias.
- **Secondary:** `primary-soft` fill, `primary-b` border and sky text.
- **Ghost:** transparent with a `border-mid` border and `text-1` text. Pressed (hover on the web) shows a sky border on `primary-soft`.
- **Danger:** `danger-soft` fill, `danger-b` border and `danger-ink` text.
- **Onboarding (`OBButtonStyle`):** the same primary at 52 pt to line up with the Apple button, plus a loading spinner and a disabled state (`card-2` fill, `text-3` text).

### Cards
- **Card (`athlyCard()`):** a `surface` fill, a `border-mid` hairline and `lg` corners, with no gradient and no shadow.
- **Highlighted (`athlyCard(glow: true)`):** a `primary-soft` fill with a `primary` border. This is the landing's selected state.
- **Insight (`athlyInsightCard()`):** a `violet-soft` fill with a `violet-b` border. Reserved for AI content.
- **Nested tiles:** use `card` or `card-2` with `sm` or `md` corners.

### Badges (`.badge` / `StatusBadgeView`)
- JetBrains Mono 600 12 in uppercase, a 28 pt pill with 12 pt horizontal padding, and a 12% tint with a 25% border in the status color. Scheduled is sky, done is success, partial is warn and skipped is `danger-ink`.

### Inputs and choice rows (onboarding kit)
- **Fields:** a `surface` fill, a `border-mid` border and `md` corners, 52 pt tall, with a 14 pt label above.
- **Focus:** a sky border and an outer 22% sky ring.
- **Error:** a danger border and an inline message in `danger-ink`.
- **Choice rows:** `surface` by default. When selected they take a `primary-soft` fill, a `primary` border and a check mark.

### Navigation
- **Floating tab bar:** a 20 pt-radius bar with a hairline border. The active item is sky on a `primary-soft` pill, inactive items are `text-3`, and labels are Space Grotesk SemiBold 11.
- **Onboarding:** a hidden navigation bar, a sky chevron back button and segmented progress bars.

### Wheel pickers
Pace, height, weight and target time use native wheel pickers with JetBrains Mono digits. Pace and target time also show the chosen value above the wheels in JetBrains Mono Bold at 40 to 44 pt, with no label above it.

## Do's and Don'ts

### Do:
- **Do** change a value in `design-system/tokens.json`, then run `npm run tokens`. Both platforms update together.
- **Do** use the CSS-mirrored Swift names (`AthlyTheme.Color.text2`, `Radius.md`, `Space.s4`, `Motion.easeOut(Motion.dFast)`).
- **Do** set comparable numbers and small labels in JetBrains Mono.
- **Do** keep a single sky-blue focal point per screen, and keep the gradient on the primary button.
- **Do** keep localized copy in `Localizable.xcstrings` (pt-BR source, with en and de).

### Don't:
- **Don't** edit `ds-tokens.css` or `DesignTokens.swift` by hand, or define colors with `Color(hex:)` in views.
- **Don't** add shadows or glows to components.
- **Don't** add a light theme.
- **Don't** use the gradient on text in the app, on backgrounds or on ordinary card borders.
- **Don't** introduce accent hues beyond sky, violet and the three semantic colors.
- **Don't** put an uppercase label above a heading or a value readout.
