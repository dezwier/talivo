import { apiFetch } from '../api'

export type UserAdminListItem = {
  id: number
  username: string
  email: string
  full_name: string | null
  lang_native: string
  lang_learning: string
  created_at: string
  is_admin: boolean
  is_subscriber: boolean
  timezone: string | null
  trophy_write_count: number
  trophy_learn_count: number
  trophy_graduate_count: number
  daily_goal: number
}

export type UserAdminListResponse = {
  items: UserAdminListItem[]
  total: number
}

export type UserSortColumn =
  | 'id'
  | 'username'
  | 'email'
  | 'created_at'
  | 'lang_native'
  | 'lang_learning'
  | 'is_admin'
  | 'trophy_write_count'
  | 'trophy_learn_count'
  | 'trophy_graduate_count'

export type UserSortDir = 'asc' | 'desc'

export type UserListParams = {
  from: string
  to: string
  nativeLanguages: string[]
  learningLanguages: string[]
  search: string
  sortBy: UserSortColumn
  sortDir: UserSortDir
  skip: number
  limit: number
}

function appendUserListParams(q: URLSearchParams, params: UserListParams) {
  if (params.from) q.set('from', params.from)
  if (params.to) q.set('to', params.to)
  for (const code of params.nativeLanguages) {
    q.append('native_language', code)
  }
  for (const code of params.learningLanguages) {
    q.append('learning_language', code)
  }
  const search = params.search.trim()
  if (search) q.set('search', search)
  q.set('sort_by', params.sortBy)
  q.set('sort_dir', params.sortDir)
  q.set('skip', String(params.skip))
  q.set('limit', String(params.limit))
}

export function listUsersAdmin(params: UserListParams): Promise<UserAdminListResponse> {
  const q = new URLSearchParams()
  appendUserListParams(q, params)
  return apiFetch<UserAdminListResponse>(`/api/v1/admin/users?${q.toString()}`)
}

export type UserAdminUpdateRequest = {
  username?: string
  email?: string
  full_name?: string | null
  lang_native?: string
  lang_learning?: string
  is_admin?: boolean
  is_subscriber?: boolean
}

export async function updateUserAdmin(
  userId: number,
  body: UserAdminUpdateRequest,
): Promise<UserAdminListItem> {
  return apiFetch<UserAdminListItem>(`/api/v1/admin/users/${userId}`, {
    method: 'PATCH',
    body: JSON.stringify(body),
  })
}

export async function deleteUserAdmin(userId: number): Promise<void> {
  await apiFetch<void>(`/api/v1/admin/users/${userId}`, { method: 'DELETE' })
}
