# athly-frontend

The public website at https://athlyproject.app, built with [Astro](https://astro.build) as a static site.

| Path | Page | Source |
| --- | --- | --- |
| `/` | Landing page | `src/pages/index.astro` |
| `/perguntas/` | FAQ | `src/pages/perguntas/index.astro` |
| `/privacy/` | Privacy policy (PT/EN) | `src/pages/privacy.astro` |
| `/terms/` | Terms of use (PT/EN) | `src/pages/terms.astro` |
| `/support/` | Support (PT/EN) | `src/pages/support.astro` |
| `/company/` | Company information (EN) | `src/pages/company.astro` |

Copy lives in `src/data/`: `site.ts` (landing), `legal.ts` (privacy, terms, support) and
`company.ts` (legal entity details). The legal pages open in Portuguese; add `?lang=en` to
open them in English. The design system is described in `DESIGN.md`.

## Develop

Requires Node 22+.

```bash
npm install
npm run dev     # http://localhost:5173
npm run build   # static output in dist/
npm run check   # type-check .astro and .ts files
```

## Deploy

Pushing to `main` deploys `dist/` to S3 + CloudFront
(`.github/workflows/deploy-frontend-aws.yml`). The workflow also uploads each page's
`index.html` as an extension-less object (`privacy`, `terms`, ...) so links without a
trailing slash resolve.
