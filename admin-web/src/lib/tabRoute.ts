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

export function isAdminTab(value: string): value is AdminTab {
  return (ADMIN_TABS as readonly string[]).includes(value)
}

/** First path segment: `/ops` → ops, `/` or `/cards` → cards. Unknown → cards. */
export function tabFromPathname(pathname: string): AdminTab {
  const segment = pathname.split('/').filter(Boolean)[0] ?? ''
  if (!segment || segment === DEFAULT_TAB) return DEFAULT_TAB
  return isAdminTab(segment) ? segment : DEFAULT_TAB
}

export function pathForTab(tab: AdminTab): string {
  return tab === DEFAULT_TAB ? '/' : `/${tab}`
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
