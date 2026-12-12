#!/usr/bin/env node
// Generates the platform token files from design-system/tokens.json.
//   - athly-frontend/src/styles/ds-tokens.css   (CSS custom properties)
//   - athly-ios/AthlyRunner/Utils/DesignTokens.swift   (AthlyTheme.Color / Radius / Space / Motion / Gradient / FontFamily)
//   - design-system/tokens.generated.js                (token list for the reference page, athly-design-system.html)
// Usage: `npm run tokens` from the repo root. `--check` exits 1 if the generated files are out of date.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const tokens = JSON.parse(readFileSync(join(root, 'design-system/tokens.json'), 'utf8'));
const header = 'GENERATED from design-system/tokens.json by design-system/build-tokens.mjs. Do not edit; run `npm run tokens`.';

const camel = (key) => key.replace(/-([a-z0-9])/g, (_, c) => c.toUpperCase());
const hexToRgb = (hex) => {
  const h = hex.replace('#', '');
  return [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
};
const resolveHex = (ref) => {
  if (ref.startsWith('#')) return ref;
  const v = tokens.color[ref];
  if (typeof v !== 'string') throw new Error(`Color "${ref}" must be a plain hex to be used as a base`);
  return v;
};
const num = (n) => String(Number(n.toFixed(4)));

// ---------- CSS ----------
const css = [];
css.push(`/* ${header} */`, ':root {');
for (const [key, value] of Object.entries(tokens.color)) {
  if (typeof value === 'string') css.push(`  --${key}: ${value};`);
  else css.push(`  --${key}: rgba(${hexToRgb(resolveHex(value.base)).join(',')},${num(value.alpha)});`);
}
for (const [key, g] of Object.entries(tokens.gradient)) {
  css.push(`  --${key}: linear-gradient(${g.angle}deg,${g.stops.map(resolveHex).join(',')});`);
}
for (const [key, f] of Object.entries(tokens.font)) css.push(`  --${key}: '${f.family}', ${f.fallback};`);
for (const [key, v] of Object.entries(tokens.radius)) css.push(`  --${key}: ${v}px;`);
for (const [key, v] of Object.entries(tokens.space)) css.push(`  --${key}: ${v}px;`);
for (const [key, v] of Object.entries(tokens.motion)) {
  css.push(Array.isArray(v) ? `  --${key}: cubic-bezier(${v.join(',')});` : `  --${key}: ${v}ms;`);
}
css.push('}', '');

// ---------- Swift ----------
const sw = [];
sw.push(`// ${header}`, '', 'import SwiftUI', '', 'extension AthlyTheme {');
sw.push('    enum Color {');
for (const [key, value] of Object.entries(tokens.color)) {
  const name = camel(key);
  if (typeof value === 'string') sw.push(`        static let ${name} = SwiftUI.Color(hex: "${value}")`);
  else sw.push(`        static let ${name} = SwiftUI.Color(hex: "${resolveHex(value.base)}").opacity(${num(value.alpha)})`);
}
sw.push('    }', '');
sw.push('    enum Gradient {');
for (const [key, g] of Object.entries(tokens.gradient)) {
  if (g.angle !== 135) throw new Error('Only 135deg gradients are mapped to Swift');
  sw.push(`        /// CSS \`--${key}\`: ${g.angle}°, top-leading → bottom-trailing.`);
  sw.push(`        static let ${camel(key)} = LinearGradient(`);
  sw.push(`            colors: [${g.stops.map((s) => `Color.${camel(s)}`).join(', ')}],`);
  sw.push('            startPoint: .topLeading,', '            endPoint: .bottomTrailing', '        )');
}
sw.push('    }', '');
sw.push('    enum FontFamily {');
for (const [key, f] of Object.entries(tokens.font)) sw.push(`        static let ${camel(key)} = "${f.family}"`);
sw.push('    }', '');
sw.push('    enum Radius {');
for (const [key, v] of Object.entries(tokens.radius)) sw.push(`        static let ${camel(key.replace(/^r-/, ''))}: CGFloat = ${v}`);
sw.push('    }', '');
sw.push('    enum Space {');
for (const [key, v] of Object.entries(tokens.space)) sw.push(`        static let ${camel(key)}: CGFloat = ${v}`);
sw.push('    }', '');
sw.push('    enum Motion {');
for (const [key, v] of Object.entries(tokens.motion)) {
  if (Array.isArray(v)) {
    sw.push(`        /// CSS \`--${key}\`: cubic-bezier(${v.join(', ')}).`);
    sw.push(`        static func ${camel(key)}(_ duration: Double) -> Animation {`);
    sw.push(`            .timingCurve(${v.join(', ')}, duration: duration)`, '        }');
  } else {
    sw.push(`        static let ${camel(key)}: Double = ${num(v / 1000)}`);
  }
}
sw.push('    }', '}', '');

// ---------- Reference data (design-system/athly-design-system.html reads this; works over file://) ----------
const ref = { color: [], gradient: [], font: [], radius: [], space: [], motion: [] };
for (const [key, value] of Object.entries(tokens.color)) {
  ref.color.push(typeof value === 'string'
    ? { css: `--${key}`, swift: `AthlyTheme.Color.${camel(key)}`, hex: value }
    : { css: `--${key}`, swift: `AthlyTheme.Color.${camel(key)}`, hex: resolveHex(value.base), alpha: value.alpha, base: value.base });
}
for (const [key, g] of Object.entries(tokens.gradient)) ref.gradient.push({ css: `--${key}`, swift: `AthlyTheme.Gradient.${camel(key)}`, angle: g.angle, stops: g.stops });
for (const [key, f] of Object.entries(tokens.font)) ref.font.push({ css: `--${key}`, swift: `AthlyTheme.FontFamily.${camel(key)}`, family: f.family });
for (const [key, v] of Object.entries(tokens.radius)) ref.radius.push({ css: `--${key}`, swift: `AthlyTheme.Radius.${camel(key.replace(/^r-/, ''))}`, value: v });
for (const [key, v] of Object.entries(tokens.space)) ref.space.push({ css: `--${key}`, swift: `AthlyTheme.Space.${camel(key)}`, value: v });
for (const [key, v] of Object.entries(tokens.motion)) {
  ref.motion.push(Array.isArray(v)
    ? { css: `--${key}`, swift: `AthlyTheme.Motion.${camel(key)}(_:)`, curve: v }
    : { css: `--${key}`, swift: `AthlyTheme.Motion.${camel(key)}`, ms: v });
}
const refJs = `/* ${header} */\nwindow.ATHLY_TOKENS = ${JSON.stringify(ref, null, 2)};\n`;

const outputs = [
  [join(root, 'athly-frontend/src/styles/ds-tokens.css'), css.join('\n')],
  [join(root, 'athly-ios/AthlyRunner/Utils/DesignTokens.swift'), sw.join('\n')],
  [join(root, 'design-system/tokens.generated.js'), refJs],
];

if (process.argv.includes('--check')) {
  const stale = outputs.filter(([path, text]) => {
    try { return readFileSync(path, 'utf8') !== text; } catch { return true; }
  });
  for (const [path] of stale) console.error(`out of date: ${path}`);
  process.exit(stale.length ? 1 : 0);
}
for (const [path, text] of outputs) {
  writeFileSync(path, text);
  console.log(`wrote ${path.replace(root + '/', '')}`);
}
