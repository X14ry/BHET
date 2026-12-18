import { fileURLToPath } from 'node:url';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

// The Node.js API server (backend/src/app.js) serves the built panel at /admin,
// so `npm run build` writes straight into backend/public/admin.
// `npm run dev` serves the panel with hot reload on http://localhost:5173/admin/
// and forwards /api to the API server (API_ORIGIN, default http://localhost:4000).
// `npm test` runs the Vitest tests (src/**/*.test.{js,jsx}) in jsdom.
export default defineConfig({
  base: '/admin/',
  plugins: [react()],
  build: {
    outDir: fileURLToPath(new URL('../backend/public/admin', import.meta.url)),
    emptyOutDir: true,
  },
  server: {
    proxy: {
      '/api': process.env.API_ORIGIN || 'http://localhost:4000',
    },
  },
  test: {
    environment: 'jsdom',
    setupFiles: ['./src/test/setup.js'],
    include: ['src/**/*.test.{js,jsx}'],
    restoreMocks: true,
  },
});
