import { useEffect, useId, useLayoutEffect, useState } from 'react'
import './App.css'
import { AnalyticsTab } from './features/analytics/AnalyticsTab'
import { LearnTab } from './features/learn/LearnTab'
import { GuidesTab } from './features/guides/GuidesTab'
import { ReportTab } from './features/report/ReportTab'
import { UserTab } from './features/user/UserTab'
import { ConfigTab } from './features/config/ConfigTab'
import { OpsTab } from './features/ops/OpsTab'
import { GATEWAY } from './lib/gateway'
import {
  emptyVisitedTabs,
  pathForTab,
  tabFromPathname,
  type AdminTab,
} from './lib/tabRoute'
import {
  applyTheme,
  getThemePreference,
  setThemePreference,
  type ThemePreference,
} from './lib/theme'

function App() {
  const [tab, setTab] = useState<AdminTab>(() => tabFromPathname(window.location.pathname))
  const [visited, setVisited] = useState<Record<AdminTab, boolean>>(() =>
    emptyVisitedTabs(tabFromPathname(window.location.pathname)),
  )

  function goToTab(next: AdminTab) {
    setTab(next)
    setVisited((v) => ({ ...v, [next]: true }))
    const path = pathForTab(next, window.location.pathname)
    if (window.location.pathname !== path) {
      window.history.pushState(null, '', path)
    }
  }

  useEffect(() => {
    function onPopState() {
      const next = tabFromPathname(window.location.pathname)
      setTab(next)
      setVisited((v) => ({ ...v, [next]: true }))
    }
    window.addEventListener('popstate', onPopState)
    return () => window.removeEventListener('popstate', onPopState)
  }, [])

  const [themePref, setThemePref] = useState<ThemePreference>(() => getThemePreference())

  useLayoutEffect(() => {
    // Behind the gateway the site's page sets the theme (see lib/gateway.ts).
    if (!GATEWAY) applyTheme(themePref)
  }, [themePref])

  const themeSwitchId = useId()
  const themeSwitchLabelId = `${themeSwitchId}-label`

  function toggleTheme() {
    const next: ThemePreference = themePref === 'dark' ? 'light' : 'dark'
    setThemePref(next)
    setThemePreference(next)
  }

  return (
    <div className="app app--authenticated">
      <header className="app-chrome">
        {!GATEWAY && <h1 className="app-chrome-title">Admin</h1>}
        <nav className="app-nav tabs" aria-label="Sections">
          <button
            type="button"
            className={tab === 'cards' ? 'tab active' : 'tab'}
            onClick={() => goToTab('cards')}
          >
            Cards
          </button>
          <button
            type="button"
            className={tab === 'learn' ? 'tab active' : 'tab'}
            onClick={() => goToTab('learn')}
          >
            Learn
          </button>
          <button
            type="button"
            className={tab === 'guides' ? 'tab active' : 'tab'}
            onClick={() => goToTab('guides')}
          >
            Guides
          </button>
          <button
            type="button"
            className={tab === 'user' ? 'tab active' : 'tab'}
            onClick={() => goToTab('user')}
          >
            User
          </button>
          <button
            type="button"
            className={tab === 'report' ? 'tab active' : 'tab'}
            onClick={() => goToTab('report')}
          >
            Report
          </button>
          <button
            type="button"
            className={tab === 'config' ? 'tab active' : 'tab'}
            onClick={() => goToTab('config')}
          >
            Config
          </button>
          <button
            type="button"
            className={tab === 'ops' ? 'tab active' : 'tab'}
            onClick={() => goToTab('ops')}
          >
            Ops
          </button>
        </nav>
        {/* Behind the gateway, the site's top bar has the theme toggle. */}
        {!GATEWAY && <div className="top-bar-end">
          <div className="theme-toggle-wrap">
            <span className="theme-toggle-label" id={themeSwitchLabelId}>
              Dark
            </span>
            <button
              type="button"
              id={themeSwitchId}
              role="switch"
              aria-checked={themePref === 'dark'}
              aria-labelledby={themeSwitchLabelId}
              className="theme-toggle"
              onClick={toggleTheme}
            >
              <span className="theme-toggle-knob" aria-hidden />
            </button>
          </div>
        </div>}
      </header>
      <main className="main main--with-bottom-nav">
        {visited.cards && (
          <div className="tab-panel" hidden={tab !== 'cards'}>
            <AnalyticsTab />
          </div>
        )}
        {visited.learn && (
          <div className="tab-panel" hidden={tab !== 'learn'}>
            <LearnTab />
          </div>
        )}
        {visited.guides && (
          <div className="tab-panel" hidden={tab !== 'guides'}>
            <GuidesTab />
          </div>
        )}
        {visited.user && (
          <div className="tab-panel" hidden={tab !== 'user'}>
            <UserTab />
          </div>
        )}
        {visited.report && (
          <div className="tab-panel" hidden={tab !== 'report'}>
            <ReportTab />
          </div>
        )}
        {visited.config && (
          <div className="tab-panel" hidden={tab !== 'config'}>
            <ConfigTab />
          </div>
        )}
        {visited.ops && (
          <div className="tab-panel" hidden={tab !== 'ops'}>
            <OpsTab />
          </div>
        )}
      </main>
    </div>
  )
}

export default App
