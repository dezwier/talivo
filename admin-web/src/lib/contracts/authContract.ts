import { apiUrl, getApiClientKey } from '../config'

export type AuthLoginRequest = {
  username: string
  password: string
}

export type AuthLoginResponse = {
  access_token: string
  user?: { is_admin?: boolean }
}

export async function postAuthLogin(
  body: AuthLoginRequest,
  signal: AbortSignal,
): Promise<Response> {
  const headers: Record<string, string> = { 'Content-Type': 'application/json' }
  const apiKey = getApiClientKey()
  if (apiKey) {
    headers['X-API-Key'] = apiKey
  }
  return fetch(apiUrl('/api/v1/auth/login'), {
    method: 'POST',
    headers,
    body: JSON.stringify(body),
    signal,
  })
}
