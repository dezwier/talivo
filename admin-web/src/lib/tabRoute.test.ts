import { describe, expect, it } from 'vitest'
import {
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

  it('builds paths for tabs', () => {
    expect(pathForTab('cards')).toBe('/')
    expect(pathForTab('ops')).toBe('/ops')
    expect(pathForTab('config')).toBe('/config')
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
