import { useQuery } from '@tanstack/react-query'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  fetchAdminOps,
  type AdminOpsHint,
  type AdminOpsHotPathStats,
} from '../../lib/contracts/adminOpsContract'

const HOT_PATH_LABELS: Record<string, string> = {
  '/api/v1/dictionary': 'Dictionary',
  '/api/v1/lessons/complete': 'Lesson complete',
  '/api/v1/lessons/generate': 'Lesson generate',
}

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed'
}

function fmt(value: number | null | undefined): string {
  if (value === null || value === undefined) return '—'
  return String(value)
}

function fmtMs(value: number | null | undefined): string {
  if (value === null || value === undefined) return '—'
  return `${value} ms`
}

function hintClass(severity: AdminOpsHint['severity']): string {
  if (severity === 'error') return 'ops-hint ops-hint--error'
  if (severity === 'warning') return 'ops-hint ops-hint--warning'
  return 'ops-hint ops-hint--info'
}

function Metric({ label, value, note }: { label: string; value: string; note?: string }) {
  return (
    <div className="ops-metric">
      <span className="ops-metric-label">{label}</span>
      <span className="ops-metric-value">{value}</span>
      {note ? <span className="ops-metric-note muted">{note}</span> : null}
    </div>
  )
}

function HotPathRow({ path, stats }: { path: string; stats: AdminOpsHotPathStats }) {
  return (
    <tr>
      <td>{HOT_PATH_LABELS[path] ?? path}</td>
      <td className="ops-num">{fmt(stats.n)}</td>
      <td className="ops-num">{fmtMs(stats.p50_ms)}</td>
      <td className="ops-num">{fmtMs(stats.p95_ms)}</td>
      <td className="ops-num">{fmtMs(stats.max_ms)}</td>
    </tr>
  )
}

export function OpsTab() {
  const { data, isLoading, error, isFetching, dataUpdatedAt } = useQuery({
    queryKey: adminQueryKeys.ops(),
    queryFn: fetchAdminOps,
    refetchInterval: 10_000,
  })

  if (isLoading) {
    return (
      <div className="ops-tab">
        <p className="config-loading muted">Loading ops snapshot…</p>
      </div>
    )
  }

  if (error || !data) {
    return (
      <div className="ops-tab">
        <div className="config-alert config-alert--error" role="alert">
          {errMessage(error)}
        </div>
      </div>
    )
  }

  const captured = data.captured_at ? new Date(data.captured_at) : new Date(dataUpdatedAt)
  const indexes = Object.entries(data.lemma_indexes)
  const hotPaths = Object.entries(data.hot_paths)
  const queueModeLabel = data.queue_mode === 'redis' ? 'Redis' : 'In-process'
  const maxConn = data.postgres.max_connections
  const budget = data.postgres.topology_budget
  const headroom =
    maxConn != null ? Math.max(0, maxConn - budget) : null

  return (
    <div className="ops-tab">
      <header className="config-hero panel">
        <div className="config-hero-text">
          <h2>Ops</h2>
          <p className="muted">
            Live capacity on this API process. Scale the user worker when the user queue waits;
            do not add an API replica because a generate job is slow. CPU, RAM, and exceptions
            stay in Railway and Sentry.
          </p>
        </div>
        <div className="config-hero-actions">
          <span className="ops-updated muted">
            {isFetching ? 'Refreshing…' : `Updated ${captured.toLocaleTimeString()}`}
          </span>
        </div>
      </header>

      {data.hints.length > 0 ? (
        <section className="ops-hints" aria-label="Scale hints">
          {data.hints.map((hint) => (
            <div key={hint.code} className={hintClass(hint.severity)} role="status">
              <span className="ops-hint-severity">{hint.severity}</span>
              <span>{hint.message}</span>
            </div>
          ))}
        </section>
      ) : (
        <p className="ops-ok muted">No scale actions right now.</p>
      )}

      <div className="ops-grid">
        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Queues</span>
            <span className="config-badge config-badge--default">{queueModeLabel}</span>
          </header>
          <div className="ops-metrics">
            <Metric
              label="User waiting"
              value={fmt(data.queues.user_waiting)}
              note="Scale the user worker if this stays up"
            />
            <Metric
              label="Admin cron waiting"
              value={fmt(data.queues.admin_cron_waiting)}
              note="Cards cron panel if a batch is stuck"
            />
          </div>
        </article>

        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Postgres / pool</span>
          </header>
          <div className="ops-metrics">
            <Metric
              label="Checked out"
              value={`${fmt(data.pool.checkedout)} / ${fmt(data.pool.process_limit ?? data.postgres.process_limit)}`}
              note="This process only"
            />
            <Metric
              label="max_connections"
              value={fmt(maxConn)}
              note={`Topology budget ${budget}; headroom ${fmt(headroom)}`}
            />
          </div>
        </article>

        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Traffic since restart</span>
          </header>
          <div className="ops-metrics">
            <Metric label="JSON" value={fmt(data.traffic.json_n)} />
            <Metric
              label="Assets"
              value={fmt(data.traffic.assets_n)}
              note="Process-local; resets on deploy"
            />
          </div>
        </article>

        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Lemma indexes</span>
          </header>
          <ul className="ops-index-list">
            {indexes.map(([name, present]) => (
              <li key={name} className={present ? 'ops-index-ok' : 'ops-index-missing'}>
                <code>{name}</code>
                <span>{present ? 'present' : 'missing'}</span>
              </li>
            ))}
          </ul>
        </article>
      </div>

      <article className="config-field-card config-field-card--wide">
        <header className="config-field-header">
          <span className="config-field-label">Hot paths</span>
          <span className="muted">Last 200 samples on this process</span>
        </header>
        <div className="table-wrap">
          <table className="data-table">
            <thead>
              <tr>
                <th>Path</th>
                <th className="ops-num">n</th>
                <th className="ops-num">p50</th>
                <th className="ops-num">p95</th>
                <th className="ops-num">max</th>
              </tr>
            </thead>
            <tbody>
              {hotPaths.map(([path, stats]) => (
                <HotPathRow key={path} path={path} stats={stats} />
              ))}
            </tbody>
          </table>
        </div>
      </article>
    </div>
  )
}
