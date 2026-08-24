export const ADMIN_TABS = [
  'cards',
  'learn',
  'guides',
  'user',
  'report',
  'config',
  'ops',
] as const

export type AdminTab = (typeof ADMIN_TABS)[number]

export const DEFAULT_TAB: AdminTab = 'cards'

/** Path prefix when admin-web is served at `https://www.talivo.org/admin/`. */
const ADMIN_MOUNT = 'admin'

export function isAdminTab(value: string): value is AdminTab {
  return (ADMIN_TABS as readonly string[]).includes(value)
}

function pathSegments(pathname: string): string[] {
  return pathname.split('/').filter(Boolean)
}

export function adminPathPrefix(pathname: string): string {
  return pathSegments(pathname)[0] === ADMIN_MOUNT ? `/${ADMIN_MOUNT}` : ''
}

function tabSegment(pathname: string): string {
  const parts = pathSegments(pathname)
  const rest = parts[0] === ADMIN_MOUNT ? parts.slice(1) : parts
  return rest[0] ?? ''
}

/** `/ops` and `/admin/ops` → ops. `/`, `/cards`, `/admin`, `/admin/` → cards. */
export function tabFromPathname(pathname: string): AdminTab {
  const segment = tabSegment(pathname)
  if (!segment || segment === DEFAULT_TAB) return DEFAULT_TAB
  return isAdminTab(segment) ? segment : DEFAULT_TAB
}

export function pathForTab(tab: AdminTab, currentPathname: string = '/'): string {
  const prefix = adminPathPrefix(currentPathname)
  if (tab === DEFAULT_TAB) return prefix ? `${prefix}/` : '/'
  return `${prefix}/${tab}`
}

export function emptyVisitedTabs(active: AdminTab): Record<AdminTab, boolean> {
  return {
    cards: active === 'cards',
    learn: active === 'learn',
    guides: active === 'guides',
    user: active === 'user',
    report: active === 'report',
    config: active === 'config',
    ops: active === 'ops',
  }
}
