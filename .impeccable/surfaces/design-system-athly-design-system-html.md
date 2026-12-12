---
version: 1
slug: "design-system-athly-design-system-html"
primary_target: "design-system/athly-design-system.html"
related_targets: []
---

# Surface: Athly design-system reference (design-system/athly-design-system.html)

Mode: Read. Audience: developers and agents building app (SwiftUI) or landing (Astro) screens. Job: look up a token or component, see its exact value, contrast and states, and copy its CSS or Swift name. Language: pt-BR. Constraints: world fixed by DESIGN.md and design-system/tokens.json; every token value is read at runtime from the generated files (ds-tokens.css, tokens.generated.js), never typed into the page. No v1→v2 history, no screen mockups. Opens over file:// with no server.

## Direction contract
THESIS: A lookup sheet, not a showcase. Every value on the page comes from the generated token files, each shown with its CSS and Swift name. It refuses the hero-plus-stats showcase and the before/after story of the old file.
OWN-WORLD: The system documents itself: a night canvas, surface panels with 12% hairlines, JetBrains Mono for every name and value, sky only on interactive and focus elements, violet only on the AI callout specimen. No glow and no gradient beyond the primary button specimen.
STORY: Builders find a token or component in seconds, see its value, contrast and states, then copy the CSS or Swift name and leave.
FIRST VIEWPORT: Left, a sticky section index. Top, the title "Sistema de design Athly", the source line (tokens.json → npm run tokens) and a CSS | Swift switch. Main column, opening directly on Cor: the four surfaces drawn as real nested layers beside their token rows.
FORM: A two-column docs layout with a sticky index, chosen directly by the agent with no concept roll; the user pinned the world and content, not the form, and this is disclosed to the user. seed: none (roll skipped; open until the user rolls or pins the form)
SIGNATURE: The CSS | Swift switch flips every token name on the page at once (persisted). Clicking any name copies it and confirms it in place.
FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
