import { useEffect, useMemo, useState, type FormEvent } from 'react'
import {
  updateUserAdmin,
  type UserAdminListItem,
} from '../../lib/contracts/adminUserContract'

type LanguageOption = {
  language_code: string
  language_name: string
}

type Props = {
  user: UserAdminListItem | null
  languageOptions: LanguageOption[]
  onCancel: () => void
  onSaved: () => void | Promise<void>
}

function fieldValue(value: string | null | undefined): string {
  return value ?? ''
}

export function EditUserDialog({ user, languageOptions, onCancel, onSaved }: Props) {
  const [username, setUsername] = useState('')
  const [fullName, setFullName] = useState('')
  const [email, setEmail] = useState('')
  const [langNative, setLangNative] = useState('')
  const [langLearning, setLangLearning] = useState('')
  const [isAdmin, setIsAdmin] = useState(false)
  const [isSubscriber, setIsSubscriber] = useState(false)
  const [saving, setSaving] = useState(false)
  const [err, setErr] = useState<string | null>(null)

  const sortedLanguages = useMemo(() => {
    const byCode = new Map(languageOptions.map((lang) => [lang.language_code, lang]))
    if (user?.lang_native && !byCode.has(user.lang_native)) {
      byCode.set(user.lang_native, {
        language_code: user.lang_native,
        language_name: user.lang_native.toUpperCase(),
      })
    }
    if (user?.lang_learning && !byCode.has(user.lang_learning)) {
      byCode.set(user.lang_learning, {
        language_code: user.lang_learning,
        language_name: user.lang_learning.toUpperCase(),
      })
    }
    return [...byCode.values()].sort((a, b) =>
      a.language_name.localeCompare(b.language_name),
    )
  }, [languageOptions, user])

  useEffect(() => {
    if (!user) return
    setUsername(user.username)
    setFullName(fieldValue(user.full_name))
    setEmail(user.email)
    setLangNative(user.lang_native)
    setLangLearning(user.lang_learning)
    setIsAdmin(user.is_admin)
    setIsSubscriber(user.is_subscriber)
    setErr(null)
  }, [user])

  if (!user) return null

  const userId = user.id

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    const trimmedUsername = username.trim()
    const trimmedEmail = email.trim()
    if (trimmedUsername.length < 3) {
      setErr('Username must be at least 3 characters')
      return
    }
    if (!trimmedEmail) {
      setErr('Email is required')
      return
    }
    if (!langNative.trim()) {
      setErr('Native language is required')
      return
    }
    setSaving(true)
    setErr(null)
    try {
      await updateUserAdmin(userId, {
        username: trimmedUsername,
        email: trimmedEmail,
        full_name: fullName.trim() || null,
        lang_native: langNative.trim(),
        lang_learning: langLearning.trim(),
        is_admin: isAdmin,
        is_subscriber: isSubscriber,
      })
      await onSaved()
    } catch (e: unknown) {
      setErr(e instanceof Error ? e.message : 'Update failed')
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="modal-backdrop" role="presentation" onClick={onCancel}>
      <div
        className="modal modal-concept-edit"
        role="dialog"
        aria-labelledby="edit-user-title"
        aria-modal="true"
        onClick={(e) => e.stopPropagation()}
      >
        <h2 id="edit-user-title">Edit user #{user.id}</h2>
        <form className="concept-edit-form" onSubmit={(e) => void onSubmit(e)}>
          <label>
            Username
            <input
              value={username}
              onChange={(e) => setUsername(e.target.value)}
              required
              minLength={3}
              disabled={saving}
            />
          </label>
          <label>
            Name
            <input
              value={fullName}
              onChange={(e) => setFullName(e.target.value)}
              disabled={saving}
            />
          </label>
          <label>
            Email
            <input
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
              disabled={saving}
            />
          </label>
          <div className="concept-edit-form-row">
            <label>
              Native language
              <select
                value={langNative}
                onChange={(e) => setLangNative(e.target.value)}
                required
                disabled={saving}
              >
                {sortedLanguages.map((lang) => (
                  <option key={`native-${lang.language_code}`} value={lang.language_code}>
                    {lang.language_name} ({lang.language_code})
                  </option>
                ))}
              </select>
            </label>
            <label>
              Learning language
              <select
                value={langLearning}
                onChange={(e) => setLangLearning(e.target.value)}
                disabled={saving}
              >
                <option value="">—</option>
                {sortedLanguages.map((lang) => (
                  <option key={`learning-${lang.language_code}`} value={lang.language_code}>
                    {lang.language_name} ({lang.language_code})
                  </option>
                ))}
              </select>
            </label>
          </div>
          <label>
            <input
              type="checkbox"
              checked={isSubscriber}
              onChange={(e) => setIsSubscriber(e.target.checked)}
              disabled={saving}
            />
            Subscriber
          </label>
          <label>
            <input
              type="checkbox"
              checked={isAdmin}
              onChange={(e) => setIsAdmin(e.target.checked)}
              disabled={saving}
            />
            Admin
          </label>
          {err && <p className="error">{err}</p>}
          <div className="modal-actions">
            <button type="button" className="btn" onClick={onCancel} disabled={saving}>
              Cancel
            </button>
            <button type="submit" className="btn" disabled={saving}>
              {saving ? 'Saving…' : 'Save'}
            </button>
          </div>
        </form>
      </div>
    </div>
  )
}
