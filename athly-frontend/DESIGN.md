# Athly landing v2: design notes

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
Source of truth: `../design-system/athly-design-system.html` (Athly Design System v2). Tokens are copied
verbatim into `src/styles/tokens.css`; components follow its specs.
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

## Composition plan
```
HERO (aquecimento)    [meta: Quarta · Intervalado]                 [00:00]
                      PLANO DE CORRIDA COM IA
                      QUE SE AJUSTA TODA SEMANA            lead / CTA
TIRO 1 (dark, poster) TIRO 1/4 mega mono   |  h2 + 5 questions list (index rows)
REC 1 (light, statement) “Recuperação. 90 segundos.” set large + one sentence
TIRO 2 (dark, data)   the week typeset as a timetable, SEG..DOM rows
REC 2 (light)         cue + lock screen sentence
TIRO 3 (dark, pair)   prescrito | executado two big columns of numbers
REC 3 (light)         cue + HR zones as five rules
TIRO 4 (dark, split)  two goal types typeset huge, left/right
DESAQUEC. (light)     3 questions, link to /perguntas/
FINALE (ink)          next week: 7 bars rise, CTA, footer links
```
Genericness test: a generic model would ship phone mockups and three feature cards (v1 did
the phones). Changed: no device mockups, no cards; the product is shown through its own data
typeset (week table, prescribed vs executed, cues).
