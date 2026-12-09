// Assembles the deployable site in dist/ after `vite build`:
//   - the React app's entry moves from dist/index.html to dist/app.html
//     (CloudFront serves app.html for app routes: /login, /app/*, /privacy, ...)
//   - the Astro landing (landing/) is built and copied over dist/, so its
//     index.html becomes the home page at https://athlyproject.app/
import { execSync } from "node:child_process";
import { cpSync, existsSync, renameSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const dist = resolve(root, "dist");
const landing = resolve(root, "landing");

if (!existsSync(resolve(dist, "index.html"))) {
  throw new Error("dist/index.html not found: run `vite build` first.");
}

renameSync(resolve(dist, "index.html"), resolve(dist, "app.html"));

const run = (cmd, cwd) => execSync(cmd, { cwd, stdio: "inherit" });
if (!existsSync(resolve(landing, "node_modules"))) run("npm ci", landing);
run("npm run build", landing);
cpSync(resolve(landing, "dist"), dist, { recursive: true });

console.log("Site assembled: dist/index.html (landing) + dist/app.html (React app)");
