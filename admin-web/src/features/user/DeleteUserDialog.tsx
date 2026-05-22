import { useEffect, useState } from 'react'
import type { UserAdminListItem } from '../../lib/contracts/adminUserContract'

const CONFIRM_TEXT = 'DELETE'

const DELETE_BODY =
  'This will permanently delete the account and all associated data: profile, topic subscriptions, lessons, exercises, cards, and concepts they created (where no one else has cards). Shared concepts and lemmas are kept with creator references cleared. This cannot be undone.'

type Props = {
  user: UserAdminListItem | null
  deleting: boolean
  error: string | null
  onCancel: () => void
  onConfirm: () => void
}

export function DeleteUserDialog({ user, deleting, error, onCancel, onConfirm }: Props) {
  const [confirmText, setConfirmText] = useState('')

  useEffect(() => {
    if (user) {
      setConfirmText('')
    }
  }, [user])

  if (!user) return null

  const canConfirm = confirmText.trim() === CONFIRM_TEXT

  return (
    <div className="modal-backdrop" role="presentation" onClick={onCancel}>
      <div
        className="modal"
        role="dialog"
        aria-labelledby="delete-user-title"
        aria-modal="true"
        onClick={(e) => e.stopPropagation()}
      >
        <h2 id="delete-user-title">Delete account</h2>
        <p className="muted">
          User #{user.id} — {user.username} ({user.email})
        </p>
        <p>{DELETE_BODY}</p>
        <p>
          Type <strong>{CONFIRM_TEXT}</strong> to confirm:
        </p>
        <input
          type="text"
          className="learn-filter-input"
          value={confirmText}
          onChange={(e) => setConfirmText(e.target.value)}
          autoComplete="off"
          aria-label={`Type ${CONFIRM_TEXT} to confirm`}
          disabled={deleting}
        />
        {error && <p className="error">{error}</p>}
        <div className="modal-actions">
          <button type="button" className="btn" onClick={onCancel} disabled={deleting}>
            Cancel
          </button>
          <button
            type="button"
            className="btn btn-danger"
            disabled={!canConfirm || deleting}
            onClick={onConfirm}
          >
            {deleting ? 'Deleting…' : 'Delete account'}
          </button>
        </div>
      </div>
    </div>
  )
}
