import { useEffect, useId, useLayoutEffect, useState, type FormEvent } from 'react'
import './App.css'
import { AnalyticsTab } from './features/analytics/AnalyticsTab'
import { LearnTab } from './features/learn/LearnTab'
import { GuidesTab } from './features/guides/GuidesTab'
import { ReportTab } from './features/report/ReportTab'
import { UserTab } from './features/user/UserTab'
import { ConfigTab } from './features/config/ConfigTab'
import { OpsTab } from './features/ops/OpsTab'
import {
  clearStoredToken,
  getStoredToken,
  login,
  setStoredToken,
} from './lib/auth'
import { getApiBaseUrlForDisplay } from './lib/config'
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
  const [token, setToken] = useState<string | null>(() => (GATEWAY ? 'gateway' : getStoredToken()))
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

  const [user, setUser] = useState('')
  const [pass, setPass] = useState('')
  const [loginErr, setLoginErr] = useState<string | null>(null)
  const [loginBusy, setLoginBusy] = useState(false)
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

  async function onLogin(e: FormEvent) {
    e.preventDefault()
    setLoginBusy(true)
    setLoginErr(null)
    const result = await login(user, pass)
    setLoginBusy(false)
    if (!result.ok) {
      setLoginErr(result.error)
      return
    }
    if (!result.isAdmin) {
      setLoginErr('This account is not an admin.')
      return
    }
    setStoredToken(result.token)
    setToken(result.token)
  }

  function onLogout() {
    clearStoredToken()
    setToken(null)
  }

  if (!token) {
    return (
      <div className="app login-layout">
        <div className="login-backdrop" aria-hidden="true" />
        <div className="login-center">
          <div className="login-card">
            <div className="login-brand">
              <div className="login-brand-mark" aria-hidden="true" />
              <div className="login-brand-text">
                <h1>Talivo admin</h1>
                <p className="login-subtitle">Reports and analytics</p>
              </div>
            </div>
            <p className="login-lead">Sign in with an admin account.</p>
            <form className="login-form" onSubmit={onLogin}>
              <label>
                Username or email
                <input
                  value={user}
                  onChange={(e) => setUser(e.target.value)}
                  autoComplete="username"
                  required
                  spellCheck={false}
                />
              </label>
              <label>
                Password
                <input
                  type="password"
                  value={pass}
                  onChange={(e) => setPass(e.target.value)}
                  autoComplete="current-password"
                  required
                />
              </label>
              {loginErr && <p className="error">{loginErr}</p>}
              <button type="submit" className="btn primary login-submit" disabled={loginBusy}>
                {loginBusy ? 'Signing in…' : 'Sign in'}
              </button>
            </form>
            <p className="muted api-hint">
              API: <code>{getApiBaseUrlForDisplay()}</code>
            </p>
            <details className="login-setup-details">
              <summary className="login-setup-summary">Developer setup</summary>
              <p className="muted api-hint api-hint-setup">
                Railway: set <code>VITE_API_CLIENT_KEY</code> in <code>admin-web/.env</code> (same as{' '}
                <code>API_CLIENT_SECRET</code>). Restart <code>npm run dev</code>. Account needs{' '}
                <code>is_admin</code>.
              </p>
            </details>
          </div>
        </div>
      </div>
    )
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
        {/* Behind the gateway, the site's top bar has the theme toggle and Log out. */}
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
          <button type="button" className="btn ghost" onClick={onLogout}>
            Log out
          </button>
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
