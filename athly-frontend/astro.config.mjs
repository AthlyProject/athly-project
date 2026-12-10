import { defineConfig } from 'astro/config';
import sitemap from '@astrojs/sitemap';

// Assumption: the production domain the iOS app links to. Canonical, OG and sitemap use it.
export default defineConfig({
  site: 'https://athlyproject.app',
  trailingSlash: 'never',
  // /v2 is the landing under test (noindex); keep it out of the sitemap until it replaces /.
  integrations: [sitemap({ filter: (page) => !/\/v2(\/|$)/.test(new URL(page).pathname) })],
  prefetch: { prefetchAll: true, defaultStrategy: 'hover' },
  build: { inlineStylesheets: 'auto' },
});
