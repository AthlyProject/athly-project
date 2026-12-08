// Builds the alternative landing pages into the main app's dist/ so they ship
// with it on the same domain:
//   landings/landing1 (Astro)       -> dist/landing1  -> https://athlyproject.app/landing1/
//   landings/landing2 (static HTML) -> dist/landing2  -> https://athlyproject.app/landing2/
// Run after `vite build` (it doesn't touch anything else in dist/).
import { execSync } from "node:child_process";
import { cpSync, existsSync, rmSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const dist = resolve(root, "dist");
const landing1 = resolve(root, "landings/landing1");
const landing2 = resolve(root, "landings/landing2");

if (!existsSync(dist)) {
  throw new Error("dist/ not found: run `vite build` before building the landings.");
}

const run = (cmd, cwd) => execSync(cmd, { cwd, stdio: "inherit" });

// landing1: Astro project with base '/landing1' (see its astro.config.mjs).
if (!existsSync(resolve(landing1, "node_modules"))) run("npm ci", landing1);
run("npm run build", landing1);
rmSync(resolve(dist, "landing1"), { recursive: true, force: true });
cpSync(resolve(landing1, "dist"), resolve(dist, "landing1"), { recursive: true });

// landing2: plain static files; <base href="/landing2/"> in each page resolves its relative URLs.
rmSync(resolve(dist, "landing2"), { recursive: true, force: true });
cpSync(landing2, resolve(dist, "landing2"), {
  recursive: true,
  filter: (src) => !src.endsWith(".DS_Store"),
});

console.log("Landings built: dist/landing1, dist/landing2");
