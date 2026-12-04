import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { viteSingleFile } from 'vite-plugin-singlefile';

export default defineConfig({
  plugins: [react(), tailwindcss(), viteSingleFile()],
  envDir: false,
  define: {
    __APP_TITLE__: JSON.stringify(process.env.ISSUEDB_TITLE || 'Issue DB'),
    __PROJECT__: JSON.stringify(process.env.ISSUEDB_PROJECT || 'mock'),
    __MOCK__: JSON.stringify(process.env.ISSUEDB_MOCK !== 'false'),
  },
  build: {
    outDir: 'dist',
    emptyOutDir: true,
    target: 'es2020',
  },
});
