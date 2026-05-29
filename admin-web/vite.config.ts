import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'
import { languageFlagsPlugin } from './vite.languageFlags'

// https://vite.dev/config/
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')
  const proxyTarget =
    env.VITE_API_PROXY_TARGET?.trim() ||
    'https://archipelago-production.up.railway.app'

  return {
    plugins: [react(), languageFlagsPlugin()],
    server: {
      // Avoid browser CORS when the admin UI is on localhost and the API is on Railway.
      // Requests go to same origin (Vite); these paths are forwarded to the API.
      proxy: {
        '/api': { target: proxyTarget, changeOrigin: true },
        '/assets': { target: proxyTarget, changeOrigin: true },
      },
    },
    preview: {
      proxy: {
        '/api': { target: proxyTarget, changeOrigin: true },
        '/assets': { target: proxyTarget, changeOrigin: true },
      },
    },
  }
})
