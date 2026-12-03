import { defineConfig, loadEnv } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '');

  return {
    plugins: [react()],
    // Subdomain production menggunakan '/'. Ubah melalui VITE_BASE_PATH bila dipasang di subpath.
    base: env.VITE_BASE_PATH || '/',
    build: {
      sourcemap: false,
      chunkSizeWarningLimit: 700,
    },
    server: {
      host: '0.0.0.0',
      allowedHosts: true,
    },
    preview: {
      host: '0.0.0.0',
      allowedHosts: true,
    },
  };
});