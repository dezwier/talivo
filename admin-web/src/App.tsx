import { useId, useLayoutEffect, useState, type FormEvent } from 'react'
import './App.css'
import { AnalyticsTab } from './features/analytics/AnalyticsTab'
import { LearnTab } from './features/learn/LearnTab'
import { ModerationTab } from './features/moderation/ModerationTab'
import { UserTab } from './features/user/UserTab'
import {
  clearStoredToken,
  getStoredToken,
  login,
  setStoredToken,
} from './lib/auth'
import { getApiBaseUrlForDisplay } from './lib/config'
import {
  applyTheme,
  getThemePreference,
  setThemePreference,
  type ThemePreference,
} from './lib/theme'

type Tab = 'cards' | 'learn' | 'user' | 'moderation'

function App() {
  const [token, setToken] = useState<string | null>(() => getStoredToken())
  const [tab, setTab] = useState<Tab>('cards')
  const [user, setUser] = useState('')
  const [pass, setPass] = useState('')
  const [loginErr, setLoginErr] = useState<string | null>(null)
  const [loginBusy, setLoginBusy] = useState(false)
  const [themePref, setThemePref] = useState<ThemePreference>(() => getThemePreference())

  useLayoutEffect(() => {
    applyTheme(themePref)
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
                <p className="login-subtitle">Moderation and analytics</p>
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
              <br />
              Railway: set <code>VITE_API_CLIENT_KEY</code> in <code>admin-web/.env</code> (same as{' '}
              <code>API_CLIENT_SECRET</code>). Restart <code>npm run dev</code>. Account needs{' '}
              <code>is_admin</code>.
            </p>
          </div>
        </div>
      </div>
    )
  }

  return (
    <div className="app">
      <header className="top-bar">
        <h1>Admin</h1>
        <nav className="tabs">
          <button
            type="button"
            className={tab === 'cards' ? 'tab active' : 'tab'}
            onClick={() => setTab('cards')}
          >
            Cards
          </button>
          <button
            type="button"
            className={tab === 'learn' ? 'tab active' : 'tab'}
            onClick={() => setTab('learn')}
          >
            Learn
          </button>
          <button
            type="button"
            className={tab === 'user' ? 'tab active' : 'tab'}
            onClick={() => setTab('user')}
          >
            User
          </button>
          <button
            type="button"
            className={tab === 'moderation' ? 'tab active' : 'tab'}
            onClick={() => setTab('moderation')}
          >
            Moderation
          </button>
        </nav>
        <div className="top-bar-end">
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
        </div>
      </header>
      <main className="main">
        {tab === 'cards' ? (
          <AnalyticsTab />
        ) : tab === 'learn' ? (
          <LearnTab />
        ) : tab === 'user' ? (
          <UserTab />
        ) : (
          <ModerationTab />
        )}
      </main>
    </div>
  )
}

export default App
