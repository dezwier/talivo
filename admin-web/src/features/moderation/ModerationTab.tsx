import { useCallback, useEffect, useState } from 'react'
import { apiFetch, apiFetchBlob } from '../../lib/api'

const STATUSES = ['new', 'in_review', 'resolved', 'dismissed'] as const

type ReportItem = {
  id: number
  concept_id: number
  concept_term: string
  lemma_source_id: number | null
  lemma_target_id: number | null
  reason_code: string
  reason_text: string | null
  status: string
  priority: number | null
  created_at: string
  image_url: string | null
  reported_by_user_id: number
  owned_by_user_id: number
}

type ListResponse = { items: ReportItem[]; total: number }
type StatsResponse = { by_status: { status: string; count: number }[] }

export function ModerationTab() {
  const [stats, setStats] = useState<StatsResponse['by_status']>([])
  const [items, setItems] = useState<ReportItem[]>([])
  const [total, setTotal] = useState(0)
  const [statusFilter, setStatusFilter] = useState<string>('')
  const [skip, setSkip] = useState(0)
  const limit = 25
  const [loading, setLoading] = useState(true)
  const [err, setErr] = useState<string | null>(null)
  const [selected, setSelected] = useState<ReportItem | null>(null)
  const [patchStatus, setPatchStatus] = useState<string>('in_review')
  const [patchPriority, setPatchPriority] = useState<string>('')
  const [patching, setPatching] = useState(false)
  const [shotLoading, setShotLoading] = useState(false)

  const loadStats = useCallback(async () => {
    try {
      const data = await apiFetch<StatsResponse>('/api/v1/admin/content-reports/stats')
      setStats(data.by_status)
    } catch {
      setStats([])
    }
  }, [])

  const loadList = useCallback(async () => {
    setLoading(true)
    setErr(null)
    try {
      const q = new URLSearchParams({ skip: String(skip), limit: String(limit) })
      if (statusFilter) q.set('status', statusFilter)
      const data = await apiFetch<ListResponse>(`/api/v1/admin/content-reports?${q}`)
      setItems(data.items)
      setTotal(data.total)
    } catch (e) {
      setErr(e instanceof Error ? e.message : 'Failed to load queue')
      setItems([])
      setTotal(0)
    } finally {
      setLoading(false)
    }
  }, [skip, statusFilter])

  useEffect(() => {
    void loadStats()
  }, [loadStats])

  useEffect(() => {
    void loadList()
  }, [loadList])

  useEffect(() => {
    if (selected) {
      setPatchStatus(selected.status)
      setPatchPriority(selected.priority != null ? String(selected.priority) : '')
    }
  }, [selected])

  async function applyPatch() {
    if (!selected) return
    setPatching(true)
    setErr(null)
    try {
      const body: { status?: string; priority?: number } = {}
      if (patchStatus !== selected.status) body.status = patchStatus
      const pr = patchPriority.trim()
      if (pr !== '') {
        const n = Math.trunc(Number(pr))
        if (!Number.isFinite(n)) {
          setErr('Priority must be a number')
          return
        }
        if (n !== selected.priority) body.priority = n
      }
      if (Object.keys(body).length === 0) {
        setErr('No changes to save')
        return
      }
      await apiFetch(`/api/v1/admin/content-reports/${selected.id}`, {
        method: 'PATCH',
        body: JSON.stringify(body),
      })
      setSelected(null)
      await loadList()
      await loadStats()
    } catch (e) {
      setErr(e instanceof Error ? e.message : 'Patch failed')
    } finally {
      setPatching(false)
    }
  }

  async function openScreenshot() {
    if (!selected) return
    setShotLoading(true)
    setErr(null)
    try {
      const blob = await apiFetchBlob(`/api/v1/admin/content-reports/${selected.id}/screenshot`)
      const u = URL.createObjectURL(blob)
      window.open(u, '_blank', 'noopener')
      window.setTimeout(() => URL.revokeObjectURL(u), 120_000)
    } catch (e) {
      setErr(e instanceof Error ? e.message : 'Could not load screenshot')
    } finally {
      setShotLoading(false)
    }
  }

  return (
    <div className="moderation">
      <section className="panel">
        <h2>Report stats</h2>
        <div className="stats-row">
          {stats.map((s) => (
            <div key={s.status} className="stat-chip">
              <span className="stat-label">{s.status}</span>
              <span className="stat-value">{s.count}</span>
            </div>
          ))}
          {stats.length === 0 && <span className="muted">No data</span>}
        </div>
      </section>

      <section className="panel">
        <h2>Queue</h2>
        <div className="row">
          <label>
            Status{' '}
            <select
              value={statusFilter}
              onChange={(e) => {
                setSkip(0)
                setStatusFilter(e.target.value)
              }}
            >
              <option value="">All</option>
              {STATUSES.map((s) => (
                <option key={s} value={s}>
                  {s}
                </option>
              ))}
            </select>
          </label>
          <button type="button" className="btn" onClick={() => void loadList()}>
            Refresh
          </button>
        </div>
        {err && <p className="error">{err}</p>}
        {loading ? (
          <p className="muted">Loading…</p>
        ) : (
          <>
            <p className="muted">
              Showing {items.length} of {total}
            </p>
            <div className="table-wrap">
              <table className="data-table">
                <thead>
                  <tr>
                    <th>ID</th>
                    <th>Concept</th>
                    <th>Reason</th>
                    <th>Status</th>
                    <th>Prio</th>
                    <th>Created</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {items.map((r) => (
                    <tr key={r.id}>
                      <td>{r.id}</td>
                      <td>{r.concept_term}</td>
                      <td>{r.reason_code}</td>
                      <td>{r.status}</td>
                      <td>{r.priority ?? '—'}</td>
                      <td>{r.created_at.slice(0, 19)}</td>
                      <td>
                        <button type="button" className="btn-sm" onClick={() => setSelected(r)}>
                          Process
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
            <div className="pager">
              <button
                type="button"
                className="btn"
                disabled={skip === 0}
                onClick={() => setSkip(Math.max(0, skip - limit))}
              >
                Previous
              </button>
              <button
                type="button"
                className="btn"
                disabled={skip + limit >= total}
                onClick={() => setSkip(skip + limit)}
              >
                Next
              </button>
            </div>
          </>
        )}
      </section>

      {selected && (
        <div className="modal-backdrop" role="presentation" onClick={() => setSelected(null)}>
          <div className="modal" role="dialog" onClick={(e) => e.stopPropagation()}>
            <h3>Report #{selected.id}</h3>
            <p>
              <strong>Concept:</strong> {selected.concept_term} ({selected.concept_id})
            </p>
            <p>
              <strong>Reason:</strong> {selected.reason_code}
              {selected.reason_text ? ` — ${selected.reason_text}` : ''}
            </p>
            <p>
              <strong>Status:</strong> {selected.status} · <strong>Priority:</strong>{' '}
              {selected.priority ?? '—'}
            </p>
            {selected.image_url && (
              <p>
                <button type="button" className="btn" onClick={() => void openScreenshot()} disabled={shotLoading}>
                  {shotLoading ? 'Loading screenshot…' : 'Open screenshot'}
                </button>
              </p>
            )}
            <div className="form-row">
              <label>
                New status{' '}
                <select value={patchStatus} onChange={(e) => setPatchStatus(e.target.value)}>
                  {STATUSES.map((s) => (
                    <option key={s} value={s}>
                      {s}
                    </option>
                  ))}
                </select>
              </label>
            </div>
            <div className="form-row">
              <label>
                Priority (integer){' '}
                <input
                  type="text"
                  inputMode="numeric"
                  placeholder="empty = unchanged"
                  value={patchPriority}
                  onChange={(e) => setPatchPriority(e.target.value)}
                />
              </label>
            </div>
            <div className="modal-actions">
              <button type="button" className="btn" onClick={() => void applyPatch()} disabled={patching}>
                {patching ? 'Saving…' : 'Save'}
              </button>
              <button type="button" className="btn ghost" onClick={() => setSelected(null)}>
                Cancel
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
