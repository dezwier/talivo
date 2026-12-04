import { GATEWAY } from './gateway'

/**
 * API origin only (no trailing slash).
 *
 * - **Production build:** defaults to Railway; override with `VITE_API_BASE_URL`.
 * - **`npm run dev`:** uses same-origin URLs (`''`) so Vite can proxy `/api` and `/assets`
 *   to Railway and avoid browser CORS. Set `VITE_API_BASE_URL=http://localhost:8000`
 *   to talk to a local API directly (no proxy).
 */
const DEFAULT_API_BASE = 'https://archipelago-production.up.railway.app'

function isLocalApiUrl(url: string): boolean {
  try {
    const u = new URL(url)
    return u.hostname === 'localhost' || u.hostname === '127.0.0.1'
  } catch {
    return false
  }
}

export function getApiBaseUrl(): string {
  const raw = (import.meta.env.VITE_API_BASE_URL as string | undefined)?.trim()

  if (import.meta.env.DEV) {
    if (raw && isLocalApiUrl(raw)) {
      return raw.replace(/\/$/, '')
    }
    return ''
  }

  if (!raw) {
    return DEFAULT_API_BASE
  }
  return raw.replace(/\/$/, '')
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
 * Same value as the mobile app’s `API_CLIENT_KEY` / `X-API-Key` header.
 * Required when the Railway API has `API_CLIENT_SECRET` set (production).
 */
export function getApiClientKey(): string | null {
  // Behind the admin gateway, nginx adds the key; the bundle must not carry it.
  if (GATEWAY) {
    return null
  }
  const raw = import.meta.env.VITE_API_CLIENT_KEY as string | undefined
  if (!raw || !raw.trim()) {
    return null
  }
  return raw.trim()
}

/** Human-readable API target for the login hint (avoids empty string in dev). */
export function getApiBaseUrlForDisplay(): string {
  if (import.meta.env.DEV && getApiBaseUrl() === '') {
    return `${DEFAULT_API_BASE} (via Vite dev proxy — same origin)`
  }
  return getApiBaseUrl() || DEFAULT_API_BASE
}

/**
 * Absolute URL for **static files on the API** (`/assets/...` — report screenshots, etc.).
 * Always uses the real API host (Railway), not the Vite dev origin, so links and `img[src]`
 * load files that exist on the server. In dev with a local API, uses `VITE_API_BASE_URL`.
 */
export function assetUrl(path: string): string {
  const trimmed = path.trim()
  if (/^https?:\/\//i.test(trimmed)) {
    return trimmed
  }
  const p = trimmed.startsWith('/') ? trimmed : `/${trimmed}`
  const raw = (import.meta.env.VITE_API_BASE_URL as string | undefined)?.trim()
  if (import.meta.env.DEV && raw && isLocalApiUrl(raw)) {
    return `${raw.replace(/\/$/, '')}${p}`
  }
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
