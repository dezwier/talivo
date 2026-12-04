import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'
import { languageFlagsPlugin } from './vite.languageFlags'

// https://vite.dev/config/
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')
  const proxyTarget =
    env.VITE_API_PROXY_TARGET?.trim() ||
    'https://archipelago-production.up.railway.app'
  // The admin has no login of its own. In production the learnfromdata gateway's nginx adds
  // these headers after its Google sign-in; in dev this proxy adds them, so they never reach
  // the bundle. ADMIN_GATEWAY_KEY is the API's admin_gateway_key; the API then acts as its
  // ADMIN_GATEWAY_USER_EMAIL.
  const signed: Record<string, string> = {}
  if (env.API_CLIENT_KEY?.trim()) signed['X-API-Key'] = env.API_CLIENT_KEY.trim()
  if (env.ADMIN_GATEWAY_KEY?.trim()) signed['X-Admin-Gateway-Key'] = env.ADMIN_GATEWAY_KEY.trim()
  const apiProxy = { target: proxyTarget, changeOrigin: true, headers: signed }
  const rawBase = env.VITE_BASE_PATH?.trim()
  const base =
    !rawBase || rawBase === '/'
      ? '/'
      : rawBase.endsWith('/')
        ? rawBase
        : `${rawBase}/`

  return {
    base,
    plugins: [react(), languageFlagsPlugin()],
    server: {
      // Same origin (Vite); these paths are forwarded, signed, to the API.
      proxy: { '/api': apiProxy, '/assets': apiProxy },
    },
    preview: {
      proxy: { '/api': apiProxy, '/assets': apiProxy },
    },
  }
})
