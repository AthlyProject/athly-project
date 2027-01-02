# Athly website: design notes

> The home page is now "Monte sua semana" (`src/pages/index.astro`, `src/layouts/BaseV2.astro`,
> `src/styles/v2.css`). The concept, composition plan and rules below were written for the previous
> interval-session home page, which has been removed; its session strip and curtain remain on the inner pages.

## Brief
- Subject: Athly, an iPhone app that builds running plans with AI and rebuilds each week from
  the runs logged in Apple Health (source: athly-ios).
- Audience: Brazilian runners, from "nunca corri de forma consistente" to race preparation.
- Job: get the app installed (14 day free trial, then App Store subscription).
- Language: pt-BR. Copy source: the copywriting delivered earlier in this session.
- Assumptions: production URL https://athlyproject.app (the app links there); App Store URL
  unknown, so the CTA points to an App Store search; prices unknown, not shown.

## Concepts
| | Idea | Anchor | Signature | O/F/Fe/P |
|---|---|---|---|---|
| A. Material | The page is today's interval session: scrolling runs it block by block and a strip compares planned with done | Athly's loop: prescribed vs executed, re-planned weekly | fixed workout strip that fills; voice cues at block changes; the session folds into next week's 7 bars | 4/5/4/2 |
| B. Place | The page is a 400 m track, sections are lanes | the track | a lap drawn around the viewport | 3/3/3/4 |
| C. Formal | Everything set as pace; display width follows intensity | pace is the unit | type widens in effort | 3/4/4/3 |

Pick A: it is the product's own mechanism, so it cannot move to another brand. Steal from C:
display type widens (Archivo wdth) in effort blocks.

## Concept Card
```
Idea:        A página é um treino intervalado: rolar é correr, e o Athly compara o prescrito com o executado bloco a bloco.
Metaphor:    the structure chart of a workout (blocks over time) and the coach's voice in your ear.
Signature:   fixed workout strip: dashed prescribed blocks, executed fill driven by scroll, live clock,
             distance and pace; a voice cue line at each block change; at the end the session's
             blocks fold into one day of next week while the other six bars rise.
Emotion:     the second before the start: clock at 00:00, the first block waiting.
Motion verb: stride: even steps, settle on the beat (expo out, 40 ms staggers, blocks advance in splits).
Screenshot:  a dark tiro section, "Tiro 2 de 4" huge, the strip half full under it.
```

## System
Source of truth: `../design-system/tokens.json`, shared with the iOS app (see `../DESIGN.md`). `npm run tokens`
at the repo root generates `src/styles/ds-tokens.css`, imported first by both layouts; never edit it by hand.
- Colour: --bg #060810 (effort blocks), --surface #0F1624 (recovery bands), --card / --card-2, --primary
  #0EA5E9, --violet #7C3AED, --grad (primary to violet), --text-1/2, semantic --success/--warn/--danger.
- Type: Space Grotesk (UI and display, hero-title clamp 52 to 88px, section title 38/700), JetBrains Mono
  for every metric, timer and timestamp. Labels 11px 700 caps tracked in --primary.
- Components used: glass nav, gradient primary button with glow, secondary button, cards (standard,
  insight, plain), status badges (Agendado, Hoje, Feito, Descanso), workout cards, bar chart, the iPhone
  shell with the Run Tracking screen, the floating tab bar (as the session strip).
- Radii: --r-sm 10, --r-md 14 (buttons), --r-lg 20 (cards, strip), pill for badges.
- One deviation, for AA contrast: primary buttons lay a 22% --bg veil over --grad so the white label
  reaches 4.7:1 (white on the raw gradient's sky end is 3.1:1).
- Kept from the concept: the session strip, voice cues, the fold into next week.

## Composition plan (as built)
```
HERO (aquecimento)    H1 + lead + CTA                  | HTML iPhone running the session clock
                      scroll holds here while the phone runs the warm-up (desktop 1.4 screens,
                      phone 0.55); only the H1 and lead step back, the CTA stays at full strength
TIRO 1 (dark, split)  h2 + body + "Tiro 1/4" split line | the 5 questions as index rows
REC 1 (surface)       “Recuperação. 90 segundos.” set large | visible feature h2 + one sentence
TIRO 2 (dark, wide)   copy on top; the week as a 7-column timetable across the grid
REC 2 (surface)       cue | lock screen h2 + sentence
TIRO 3 (dark, wide)   the centrepiece: prescrito | executado, three big numbers each
REC 3 (surface)       cue | HR zones h2 + sentence + five rules
TIRO 4 (dark, split)  h2 + body | two goal cards
DESAQUEC. (surface)   3 questions, link to /perguntas/
FINALE (ink)          next week: the session folds into Wednesday, CTA, footer links
```
Sections take the height of their content; only the hero and the finale fill the viewport.

## Rules
- **The HTML iPhone stays.** It is the one device mockup, and it earns its place by running the
  same session clock as the strip. No other mockups; no screenshots in device frames until real app
  screenshots exist.
- **Gradient budget.** `--grad` appears on the primary buttons and on two headline phrases only
  ("toda semana", "correu nesta"). Counters, clocks, bars, zones and the strip are solid
  `--primary` (rest blocks at 45%).
- **No eyebrows.** The rep counter is a split line under the body ("Tiro 2/4 · 400 m a 5:08"),
  never a label above a heading. Recovery sections carry a visible h2; the voice line is the
  illustration, not the headline.
- **One CTA in view.** On phones the strip's button stays hidden while the hero CTA is on screen.
- **Phone strip.** Below 768px the session track is a 3px progress line on the strip's top edge.
- **Glows** sit on sections clipped with `clip-path: inset(0 -100vmax)`, so they reach past the
  1280px column without hard edges; `html { overflow-x: clip }` keeps the page from widening.
