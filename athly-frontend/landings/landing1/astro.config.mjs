import { defineConfig } from 'astro/config';
import sitemap from '@astrojs/sitemap';

// Assumption: the production domain the iOS app links to. Canonical, OG and sitemap use it.
export default defineConfig({
  site: 'https://athlyproject.app',
  // Served from athly-frontend's build at https://athlyproject.app/landing1/
  base: '/landing1',
  trailingSlash: 'ignore',
  integrations: [sitemap()],
  prefetch: { prefetchAll: true, defaultStrategy: 'hover' },
  build: { inlineStylesheets: 'auto' },
});
