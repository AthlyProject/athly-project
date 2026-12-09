import { defineConfig } from 'astro/config';
import sitemap from '@astrojs/sitemap';

// Assumption: the production domain the iOS app links to. Canonical, OG and sitemap use it.
export default defineConfig({
  site: 'https://athlyproject.app',
  trailingSlash: 'ignore',
  integrations: [sitemap()],
  prefetch: { prefetchAll: true, defaultStrategy: 'hover' },
  build: { inlineStylesheets: 'auto' },
});
