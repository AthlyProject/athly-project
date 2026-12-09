import { defineConfig } from 'astro/config';
import sitemap from '@astrojs/sitemap';

// Assumption: the production domain the iOS app links to. Canonical, OG and sitemap use it.
export default defineConfig({
  site: 'https://athlyproject.app',
  // Built into athly-frontend's dist/ as the home page (see scripts/build-site.mjs).
  trailingSlash: 'ignore',
  integrations: [sitemap()],
  prefetch: { prefetchAll: true, defaultStrategy: 'hover' },
  build: { inlineStylesheets: 'auto' },
});
