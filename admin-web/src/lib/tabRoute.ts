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

/** Where this build is served (VITE_BASE_PATH), e.g. `/admin/talivo/app`; '' at the root. */
const BUILD_MOUNT = import.meta.env.BASE_URL.replace(/\/+$/, '')

/** Longest-first so `/talivo/admin` wins over a bare `/admin` segment. */
const ADMIN_MOUNTS = [
  ...(BUILD_MOUNT ? [BUILD_MOUNT] : []),
  '/talivo/admin',
  '/admin',
] as const

export function isAdminTab(value: string): value is AdminTab {
  return (ADMIN_TABS as readonly string[]).includes(value)
}

export function adminPathPrefix(pathname: string): string {
  for (const mount of ADMIN_MOUNTS) {
    if (pathname === mount || pathname.startsWith(`${mount}/`)) {
      return mount
    }
  }
  return ''
}

function tabSegment(pathname: string): string {
  const prefix = adminPathPrefix(pathname)
  const rest = prefix ? pathname.slice(prefix.length) : pathname
  return rest.split('/').filter(Boolean)[0] ?? ''
}

/** `/ops`, `/admin/ops`, `/talivo/admin/ops` → ops. Bare mount → cards. */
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
