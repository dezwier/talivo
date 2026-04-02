import { apiUrl, getApiBaseUrl, getApiClientKey } from './config'
import { messageFromApiError } from './apiErrors'

const TOKEN_KEY = 'talivo_admin_token'

/** Prevents indefinite hang when the API is down or the URL is wrong. */
const LOGIN_TIMEOUT_MS = 25_000

export function getStoredToken(): string | null {
  try {
    return sessionStorage.getItem(TOKEN_KEY)
  } catch {
    return null
  }
}

export function setStoredToken(token: string): void {
  sessionStorage.setItem(TOKEN_KEY, token)
}

export function clearStoredToken(): void {
  sessionStorage.removeItem(TOKEN_KEY)
}

export type LoginResult =
  | { ok: true; token: string; isAdmin: boolean }
  | { ok: false; error: string }

export async function login(username: string, password: string): Promise<LoginResult> {
  const url = apiUrl('/api/v1/auth/login')
  let res: Response
  try {
    const signal = AbortSignal.timeout(LOGIN_TIMEOUT_MS)
    const headers: Record<string, string> = { 'Content-Type': 'application/json' }
    const apiKey = getApiClientKey()
    if (apiKey) {
      headers['X-API-Key'] = apiKey
    }
    res = await fetch(url, {
      method: 'POST',
      headers,
      body: JSON.stringify({ username, password }),
      signal,
    })
  } catch (e) {
    const base = getApiBaseUrl()
    if (e instanceof Error && e.name === 'TimeoutError') {
      return {
        ok: false,
        error: `No response from API within ${LOGIN_TIMEOUT_MS / 1000}s. Is the API running at ${base}?`,
      }
    }
    if (e instanceof TypeError) {
      const hint =
        import.meta.env.DEV && base === ''
          ? ' If the API is up, restart `npm run dev` after changing `.env`, and ensure `VITE_API_CLIENT_KEY` matches production.'
          : ' Often CORS or network: from localhost, use `npm run dev` (Vite proxies to Railway) or add your dev origin to Railway `CORS_ORIGINS`. For a local API, set `VITE_API_BASE_URL=http://localhost:8000`.'
      return {
        ok: false,
        error: `Cannot reach API (${base || 'proxy'}).${hint}`,
      }
    }
    return { ok: false, error: e instanceof Error ? e.message : 'Login failed' }
  }
  const data = (await res.json().catch(() => ({}))) as {
    access_token?: string
    user?: { is_admin?: boolean }
    detail?: string | unknown
    type?: string
  }
  if (!res.ok) {
    return {
      ok: false,
      error: messageFromApiError(data, res.status, res.statusText || 'Login failed'),
    }
  }
  const token = data.access_token
  if (!token) {
    return { ok: false, error: 'No access token in response' }
  }
  const isAdmin = Boolean(data.user?.is_admin)
  return { ok: true, token, isAdmin }
}
