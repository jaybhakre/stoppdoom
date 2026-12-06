import { fileURLToPath } from 'node:url'
import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

const repositoryRoot = fileURLToPath(new URL('..', import.meta.url))
const pagesPath = process.env.PAGES_BASE_PATH?.replace(/^\/+|\/+$/g, '')

export default defineConfig({
  base: pagesPath === undefined ? './' : pagesPath ? `/${pagesPath}/` : '/',
  plugins: [react(), tailwindcss()],
  server: { fs: { allow: [repositoryRoot] } },
  build: {
    assetsInlineLimit: 0,
    rollupOptions: {
      input: {
        home: fileURLToPath(new URL('./index.html', import.meta.url)),
        privacy: fileURLToPath(new URL('./privacy/index.html', import.meta.url)),
      },
    },
  },
})
