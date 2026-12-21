import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// Dev server on 5173; /api proxied to the backend on localhost:4000.
// In production nginx (port 8080) proxies /api/ to backend:4000 instead,
// so the app always calls relative /api paths.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      '/api': 'http://localhost:4000',
    },
  },
  preview: {
    port: 5173,
  },
});
