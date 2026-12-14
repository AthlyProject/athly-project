---
version: 1
slug: "r-views-components-athlypaywallview-swift-1d634541"
primary_target: "athly-ios/AthlyRunner/Views/Components/AthlyPaywallView.swift"
related_targets: []
---

# Surface: iOS paywall

Scope: `athly-ios/AthlyRunner/Views/Components/AthlyPaywallView.swift`. Mode: Persuade inside the app (native iOS, Night Run world inherited, no DESIGN.md change).
Audience: a runner whose 14-day trial just ended (blocking) or who taps "Assinar" on the trial banner (dismissible). Founder variant for waitlist emails.
Task: choose yearly/monthly, subscribe; or restore, sign out, delete account. Terms/privacy always visible.
Constraints: paid endpoints return 403 by now, so proof comes from the local `TrainingPlanCache`; no invented workouts. Billed amount is the most prominent price (App Review 3.1.2).

## Direction contract

THESIS: The runner's own next week is the offer. Refuses the category default of hero logo + benefit bullets + plan cards.
OWN-WORLD: Night Run. bg/surface ground, workouts as quiet list rows with JetBrains Mono weekday and distance, a lock glyph in text-3; one sky focal point (selected plan), gradient only on the primary button; no glow, no eyebrow labels.
STORY: Your plan already exists → it keeps rebuilding from your runs → unlock it.
FIRST VIEWPORT: Heading "Sua próxima semana já está pronta" over the locked workout rows; plan dock pinned at the bottom with the CTA always visible.
MEMORABLE MOMENT: The rows of their real workouts, legible and locked; selecting a plan updates the CTA in place.
STATES: loading (skeleton rows + dock spinner), plans, purchasing (CTA progress), error (inline, names recovery), unavailable (retry), no cached plan (generic capability rows, same layout).
seed: 5f41121c1e9960512c41099bf1a15d9a (dealt 7,2,5; user locked 2 "Your plan, locked")
