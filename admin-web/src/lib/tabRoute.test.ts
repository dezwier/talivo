import { describe, expect, it } from 'vitest'
import {
  adminPathPrefix,
  emptyVisitedTabs,
  isAdminTab,
  pathForTab,
  tabFromPathname,
} from './tabRoute'

describe('tabRoute', () => {
  it('maps pathnames to tabs', () => {
    expect(tabFromPathname('/')).toBe('cards')
    expect(tabFromPathname('/cards')).toBe('cards')
    expect(tabFromPathname('/cards/')).toBe('cards')
    expect(tabFromPathname('/ops')).toBe('ops')
    expect(tabFromPathname('/guides')).toBe('guides')
    expect(tabFromPathname('/learn')).toBe('learn')
    expect(tabFromPathname('/unknown')).toBe('cards')
  })

  it('maps /admin-prefixed pathnames used by the standalone admin build', () => {
    expect(tabFromPathname('/admin')).toBe('cards')
    expect(tabFromPathname('/admin/')).toBe('cards')
    expect(tabFromPathname('/admin/cards')).toBe('cards')
    expect(tabFromPathname('/admin/ops')).toBe('ops')
    expect(tabFromPathname('/admin/ops/')).toBe('ops')
    expect(tabFromPathname('/admin/guides')).toBe('guides')
  })

  it('builds paths for tabs', () => {
    expect(pathForTab('cards', '/')).toBe('/')
    expect(pathForTab('ops', '/')).toBe('/ops')
    expect(pathForTab('config', '/learn')).toBe('/config')
  })

  it('keeps the /admin prefix when the dashboard is under that mount', () => {
    expect(adminPathPrefix('/admin')).toBe('/admin')
    expect(adminPathPrefix('/admin/ops')).toBe('/admin')
    expect(adminPathPrefix('/ops')).toBe('')
    expect(pathForTab('cards', '/admin/ops')).toBe('/admin/')
    expect(pathForTab('ops', '/admin/')).toBe('/admin/ops')
    expect(pathForTab('guides', '/admin')).toBe('/admin/guides')
  })

  it('keeps the /talivo/admin prefix used on learnfromdata.ai', () => {
    expect(tabFromPathname('/talivo/admin')).toBe('cards')
    expect(tabFromPathname('/talivo/admin/')).toBe('cards')
    expect(tabFromPathname('/talivo/admin/ops')).toBe('ops')
    expect(tabFromPathname('/talivo/admin/guides')).toBe('guides')
    expect(adminPathPrefix('/talivo/admin')).toBe('/talivo/admin')
    expect(adminPathPrefix('/talivo/admin/ops')).toBe('/talivo/admin')
    expect(pathForTab('cards', '/talivo/admin/ops')).toBe('/talivo/admin/')
    expect(pathForTab('ops', '/talivo/admin/')).toBe('/talivo/admin/ops')
    expect(pathForTab('guides', '/talivo/admin')).toBe('/talivo/admin/guides')
  })

  it('narrows known tab ids', () => {
    expect(isAdminTab('ops')).toBe(true)
    expect(isAdminTab('nope')).toBe(false)
  })

  it('marks only the active tab as visited', () => {
    expect(emptyVisitedTabs('ops')).toEqual({
      cards: false,
      learn: false,
      guides: false,
      user: false,
      report: false,
      config: false,
      ops: true,
    })
  })
})
