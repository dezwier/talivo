/**
 * API origin only (no trailing slash).
 *
 * - **Production build:** `VITE_API_BASE_URL` (the gateway sets `/admin/talivo`).
 * - **`npm run dev`:** same origin (`''`): Vite proxies `/api` and `/assets` to
 *   `VITE_API_PROXY_TARGET` and signs them (see vite.config.ts).
 */
const DEFAULT_API_BASE = 'https://archipelago-production.up.railway.app'

export function getApiBaseUrl(): string {
  if (import.meta.env.DEV) return ''
  const raw = (import.meta.env.VITE_API_BASE_URL as string | undefined)?.trim()
  return (raw || DEFAULT_API_BASE).replace(/\/$/, '')
}

export function apiUrl(path: string): string {
  const base = getApiBaseUrl()
  const p = path.startsWith('/') ? path : `/${path}`
  if (base === '') {
    return p
  }
  return `${base}${p}`
}

/**
 * Absolute URL for **static files on the API** (`/assets/...` — report screenshots, etc.).
 * Always uses the real API host (Railway), not the Vite dev origin, so links and `img[src]`
 * load files that exist on the server.
 */
export function assetUrl(path: string): string {
  const trimmed = path.trim()
  if (/^https?:\/\//i.test(trimmed)) {
    return trimmed
  }
  const p = trimmed.startsWith('/') ? trimmed : `/${trimmed}`
  const raw = (import.meta.env.VITE_API_BASE_URL as string | undefined)?.trim()
  if (!import.meta.env.DEV && raw) {
    return `${raw.replace(/\/$/, '')}${p}`
  }
  const origin =
    (import.meta.env.VITE_API_PROXY_TARGET as string | undefined)?.trim() ||
    DEFAULT_API_BASE
  return `${origin.replace(/\/$/, '')}${p}`
}

/** Teaching-language flag PNGs bundled/served from admin-web (`/language-flags/…`). */
export function languageFlagUrl(code: string): string {
  const base = import.meta.env.BASE_URL.endsWith('/')
    ? import.meta.env.BASE_URL
    : `${import.meta.env.BASE_URL}/`
  return `${base}language-flags/${code.trim().toLowerCase()}.png`
}
