# athly-frontend

The public website at https://athlyproject.app.

| Path | What | Source |
| --- | --- | --- |
| `/`, `/perguntas/` | Landing page | `landing/` (Astro) |
| `/company`, `/privacy`, `/terms`, `/support` | Company and legal pages | `src/` (React + Vite) |

## Develop

```bash
npm install
npm run dev:landing   # landing page (Astro dev server)
npm run dev           # company and legal pages (Vite, http://localhost:5173/privacy)
```

## Build and deploy

```bash
npm run build
```

`vite build` outputs the React pages; `scripts/build-site.mjs` renames their entry to
`dist/app.html`, then builds the landing over `dist/` so its `index.html` is the home page.

Pushing to `main` deploys `dist/` to S3 + CloudFront
(`.github/workflows/deploy-frontend-aws.yml`). The workflow also uploads `app.html` as
`company`, `privacy`, `terms` and `support` so those paths resolve without a fallback.
