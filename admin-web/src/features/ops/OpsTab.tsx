import { useQuery } from '@tanstack/react-query'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  fetchAdminOps,
  type AdminOpsHint,
  type AdminOpsHotPathStats,
  type AdminOpsScheduledJob,
  type AdminOpsScheduledJobStatus,
} from '../../lib/contracts/adminOpsContract'

const HOT_PATH_COPY: Record<
  string,
  { label: string; what: string; good: string }
> = {
  '/api/v1/dictionary': {
    label: 'Dictionary lookup',
    what: 'Opening a word in the app.',
    good: 'Typical under 250 ms. Worry if the slower 5% stays over 1 second.',
  },
  '/api/v1/lessons/complete': {
    label: 'Finish a lesson',
    what: 'Saving progress when a lesson ends.',
    good: 'Typical under 250 ms. Worry if the slower 5% stays over 1 second.',
  },
  '/api/v1/lessons/generate': {
    label: 'Start a lesson',
    what: 'Building the next lesson. This can be slower than lookup.',
    good: 'Typical under 1 second is fine. Worry if the slower 5% stays over a few seconds.',
  },
}

const INDEX_COPY: Record<string, string> = {
  ix_lemma_concept_id_language_code: 'Find a word by concept and language',
  ix_lemma_language_code: 'List words in a language',
}

const CRON_COPY: Record<string, { label: string; what: string }> = {
  notifications: {
    label: 'Notifications',
    what: 'Cards-due and daily reminder pushes.',
  },
  trophies: {
    label: 'Trophies',
    what: 'Awards trophies that became due.',
  },
  lemma_prefill: {
    label: 'Lemma prefill',
    what: 'Fills missing lemmas on a small daily batch.',
  },
  grammar_import: {
    label: 'Grammar import',
    what: 'Imports the grammar catalog. Off unless you turn it on.',
  },
  grammar_tag_lemmas: {
    label: 'Grammar tags',
    what: 'Tags lemmas with grammar features. Off unless you turn it on.',
  },
  grammar_articles: {
    label: 'Grammar articles',
    what: 'Generates grammar articles. Off unless you turn it on.',
  },
  grammar_breakdown_prefill: {
    label: 'Grammar breakdowns',
    what: 'Prefills grammar breakdowns. Off unless you turn it on.',
  },
  media_mtime_backfill: {
    label: 'Media timestamps',
    what: 'One-shot backfill of image/audio timestamps. Off by default.',
  },
  image_prefill: {
    label: 'Image prefill',
    what: 'Generates missing concept images. Off unless you turn it on.',
  },
}

const CRON_STATUS_LABEL: Record<AdminOpsScheduledJobStatus, string> = {
  disabled: 'Off',
  ok: 'OK',
  running: 'Running',
  failed: 'Failed',
  overdue: 'Late',
  never: 'Never',
}

const SEVERITY_LABEL: Record<AdminOpsHint['severity'], string> = {
  info: 'FYI',
  warning: 'Watch',
  error: 'Fix',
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

function Guide({
  why,
  good,
  bad,
}: {
  why: string
  good: string
  bad: string
}) {
  return (
    <dl className="ops-guide">
      <div>
        <dt>Why it matters</dt>
        <dd>{why}</dd>
      </div>
      <div>
        <dt>Good</dt>
        <dd>{good}</dd>
      </div>
      <div>
        <dt>Worry when</dt>
        <dd>{bad}</dd>
      </div>
    </dl>
  )
}

function Metric({
  label,
  value,
  note,
}: {
  label: string
  value: string
  note?: string
}) {
  return (
    <div className="ops-metric">
      <span className="ops-metric-label">{label}</span>
      <span className="ops-metric-value">{value}</span>
      {note ? <span className="ops-metric-note muted">{note}</span> : null}
    </div>
  )
}

function waitingTone(n: number | null): string {
  if (n === null) return 'ops-tone'
  if (n <= 0) return 'ops-tone ops-tone--good'
  if (n >= 20) return 'ops-tone ops-tone--bad'
  return 'ops-tone ops-tone--watch'
}

function waitingCaption(n: number | null): string {
  if (n === null) return 'Unknown until the job inbox is connected.'
  if (n <= 0) return 'Nobody is waiting. This is what you want.'
  if (n >= 20) return 'A long line. If it stays this high, add a user worker.'
  return 'A short line. Fine if it returns to 0 in a minute or two.'
}

function poolTone(checkedout: number | null, limit: number | null): string {
  if (checkedout === null || !limit) return 'ops-tone'
  const ratio = checkedout / limit
  if (ratio >= 0.8) return 'ops-tone ops-tone--bad'
  if (ratio >= 0.5) return 'ops-tone ops-tone--watch'
  return 'ops-tone ops-tone--good'
}

function hotPathTone(path: string, stats: AdminOpsHotPathStats): string {
  if (stats.n === 0 || stats.p95_ms === null) return ''
  const warnAt = path.includes('generate') ? 3000 : 1000
  const okAt = path.includes('generate') ? 1000 : 250
  if (stats.p95_ms >= warnAt) return 'ops-tone--bad'
  if (stats.p95_ms >= okAt) return 'ops-tone--watch'
  return 'ops-tone--good'
}

function cronStatusClass(status: AdminOpsScheduledJobStatus): string {
  if (status === 'ok') return 'ops-cron-status ops-cron-status--ok'
  if (status === 'running') return 'ops-cron-status ops-cron-status--watch'
  if (status === 'failed' || status === 'overdue') return 'ops-cron-status ops-cron-status--bad'
  return 'ops-cron-status'
}

function cronRowClass(status: AdminOpsScheduledJobStatus): string | undefined {
  if (status === 'ok') return 'ops-tone--good'
  if (status === 'running') return 'ops-tone--watch'
  if (status === 'failed' || status === 'overdue') return 'ops-tone--bad'
  return undefined
}

function fmtWhen(iso: string | null | undefined): string {
  if (!iso) return '—'
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return '—'
  const sec = Math.round((Date.now() - d.getTime()) / 1000)
  if (sec < 45) return 'just now'
  if (sec < 3600) return `${Math.max(1, Math.round(sec / 60))} min ago`
  if (sec < 86400) return `${Math.max(1, Math.round(sec / 3600))} h ago`
  return `${Math.max(1, Math.round(sec / 86400))} d ago`
}

function fmtDuration(seconds: number | null | undefined): string {
  if (seconds === null || seconds === undefined) return '—'
  if (seconds < 1) return `${Math.round(seconds * 1000)} ms`
  if (seconds < 60) return `${seconds.toFixed(1)} s`
  const minutes = Math.floor(seconds / 60)
  const rest = Math.round(seconds % 60)
  return rest > 0 ? `${minutes}m ${rest}s` : `${minutes}m`
}

function cronCardBadge(jobs: AdminOpsScheduledJob[]): { label: string; className: string } {
  const enabled = jobs.filter((job) => job.enabled)
  if (enabled.some((job) => job.status === 'failed' || job.status === 'overdue')) {
    return { label: 'Needs a look', className: 'ops-badge-bad' }
  }
  if (enabled.some((job) => job.status === 'running' || job.status === 'never')) {
    return { label: 'Waiting', className: 'ops-badge-watch' }
  }
  if (enabled.length > 0 && enabled.every((job) => job.status === 'ok')) {
    return { label: 'On time', className: 'config-badge--default' }
  }
  return { label: 'Scheduled jobs', className: 'config-badge--default' }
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
        <p className="config-loading muted">Loading a live snapshot of the server…</p>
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
  const scheduledJobs = data.scheduled_jobs ?? []
  const cronBadge = cronCardBadge(scheduledJobs)
  const hotPaths = Object.entries(data.hot_paths)
  const jobInboxOk = data.queue_mode === 'redis'
  const maxConn = data.postgres.max_connections
  const budget = data.postgres.topology_budget
  const headroom = maxConn != null ? Math.max(0, maxConn - budget) : null
  const processLimit = data.pool.process_limit ?? data.postgres.process_limit
  const indexesOk = indexes.length > 0 && indexes.every(([, present]) => present)

  return (
    <div className="ops-tab">
      <header className="config-hero panel">
        <div className="config-hero-text">
          <h2>Is the app keeping up?</h2>
          <p className="muted">
            This page is a live health check of the running server — not a report of how many
            people signed up. It refreshes every 10 seconds. Counts of requests reset when we
            deploy. Memory, CPU, and crash reports live in Railway and Sentry, not here.
          </p>
        </div>
        <div className="config-hero-actions">
          <span className="ops-updated muted">
            {isFetching ? 'Refreshing…' : `Updated ${captured.toLocaleTimeString()}`}
          </span>
        </div>
      </header>

      {data.hints.length > 0 ? (
        <section className="ops-hints" aria-label="What to do">
          {data.hints.map((hint) => (
            <div key={hint.code} className={hintClass(hint.severity)} role="status">
              <span className="ops-hint-severity">{SEVERITY_LABEL[hint.severity]}</span>
              <span>{hint.message}</span>
            </div>
          ))}
        </section>
      ) : (
        <p className="ops-ok muted">Nothing needs attention right now.</p>
      )}

      <div className="ops-grid">
        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Waiting jobs</span>
            <span className={`config-badge ${jobInboxOk ? 'config-badge--default' : 'ops-badge-watch'}`}>
              {jobInboxOk ? 'Job inbox connected' : 'Job inbox not connected'}
            </span>
          </header>
          <Guide
            why="When a learner generates a word or image, that heavy work waits in a line so the rest of the app stays snappy."
            good="0 waiting. A brief 1–2 is normal if it drops back to 0."
            bad="The learner line stays high for several minutes, or hits 20+. Add a user worker in Railway. Do not add another API copy — that does not drain this line."
          />
          <div className="ops-metrics">
            <Metric
              label="Learner jobs waiting"
              value={fmt(data.queues.user_waiting)}
            />
            <Metric
              label="Admin batch jobs waiting"
              value={fmt(data.queues.admin_cron_waiting)}
              note={
                data.queues.admin_cron_waiting === null
                  ? 'Unknown until the job inbox is connected.'
                  : data.queues.admin_cron_waiting <= 0
                    ? 'No admin prefills waiting.'
                    : 'A prefill from the Cards tab is in line. Open that panel if it looks stuck.'
              }
            />
          </div>
          <p className={waitingTone(data.queues.user_waiting)}>
            Learner line: {waitingCaption(data.queues.user_waiting)}
          </p>
        </article>

        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Database connections</span>
          </header>
          <Guide
            why="Every request briefly borrows a connection to Postgres. There are only a few dozen available on this server. If they are all busy, new taps in the app wait."
            good="“In use now” is a small fraction of the limit (usually 30 on this server)."
            bad="In use stays near the limit. That means some screens are slow — check the speed table below. Adding another API copy uses even more connections, so fix slowness first."
          />
          <div className="ops-metrics">
            <Metric
              label="In use now / this server’s limit"
              value={`${fmt(data.pool.checkedout)} / ${fmt(processLimit)}`}
              note="Only this running copy of the API."
            />
            <Metric
              label="Postgres will allow"
              value={fmt(maxConn)}
              note={
                maxConn == null
                  ? 'Not available on this database.'
                  : `Our current setup uses at most about ${budget} (API + two workers). About ${fmt(headroom)} still unused — plenty of room.`
              }
            />
          </div>
          <p className={poolTone(data.pool.checkedout, processLimit ?? null)}>
            {data.pool.checkedout === null || !processLimit
              ? 'Connection use is unknown on this snapshot.'
              : data.pool.checkedout / processLimit >= 0.8
                ? 'Most connections are busy. Look at slow screens before adding servers.'
                : data.pool.checkedout / processLimit >= 0.5
                  ? 'Using a fair number of connections. Fine during a busy moment.'
                  : 'Connection use looks comfortable.'}
          </p>
        </article>

        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Traffic since last deploy</span>
          </header>
          <Guide
            why="A rough count of what this server has handled since it last started. It is not a health score and it is not “users online.” After images and audio move to a CDN, the files number here should stay low — phones load pictures from the CDN, not from this API."
            good="Any mix is fine. After a fresh deploy both numbers start at 0. With a CDN, files served by this API should grow much slower than app requests."
            bad="Nothing here is “bad” by itself. If files still dwarf app calls after a CDN is on, phones may still be hitting /assets on this server (old app, or ASSETS_BASE_URL unset)."
          />
          <div className="ops-metrics">
            <Metric
              label="App requests"
              value={fmt(data.traffic.json_n)}
              note="Dictionary, lessons, login, and other API calls."
            />
            <Metric
              label="Files served"
              value={fmt(data.traffic.assets_n)}
              note="Pictures and audio served by this API. After a CDN, this should stay low. Resets on deploy."
            />
          </div>
        </article>

        <article className="config-field-card">
          <header className="config-field-header">
            <span className="config-field-label">Dictionary shortcuts</span>
            <span className={`config-badge ${indexesOk ? 'config-badge--default' : 'ops-badge-bad'}`}>
              {indexesOk ? 'In place' : 'Missing'}
            </span>
          </header>
          <Guide
            why="Like the index of a book: they let the app jump to a word instead of scanning the whole dictionary. As the catalog grows, missing shortcuts make lookup slow for everyone."
            good="Both lines say present."
            bad="Either says missing. A deploy likely skipped the database update. The app still runs, but dictionary screens can get slower over time."
          />
          <ul className="ops-index-list">
            {indexes.map(([name, present]) => (
              <li key={name} className={present ? 'ops-index-ok' : 'ops-index-missing'}>
                <span>
                  {INDEX_COPY[name] ?? name}
                  <code className="ops-index-code">{name}</code>
                </span>
                <span>{present ? 'Present' : 'Missing'}</span>
              </li>
            ))}
          </ul>
        </article>
      </div>

      <article className="config-field-card config-field-card--wide">
        <header className="config-field-header">
          <span className="config-field-label">Scheduled jobs</span>
          <span className={`config-badge ${cronBadge.className}`}>{cronBadge.label}</span>
        </header>
        <Guide
          why="Railway starts a short-lived cron container every 15 minutes. The YAML schedule decides which jobs actually run in that tick — notifications every tick, trophies and lemma prefill once a day at 00:15 UTC."
          good="Enabled jobs say OK, with a last run after their due time. Off is expected for one-shot or unused jobs. Never means this server has not seen a run since we started recording."
          bad="Late means a job that used to run missed a later tick. Failed means the job ran and returned an error — check Railway cron logs for that job id."
        />
        {scheduledJobs.length === 0 ? (
          <p className="muted">No scheduled jobs were returned with this snapshot.</p>
        ) : (
          <div className="table-wrap">
            <table className="data-table">
              <thead>
                <tr>
                  <th>Job</th>
                  <th>Schedule</th>
                  <th>Status</th>
                  <th>Last run</th>
                  <th className="ops-num">Duration</th>
                </tr>
              </thead>
              <tbody>
                {scheduledJobs.map((job) => {
                  const copy = CRON_COPY[job.id]
                  const when = job.last_finished_at ?? job.last_started_at
                  return (
                    <tr key={job.id} className={cronRowClass(job.status)}>
                      <td>
                        <div className="ops-path-label">{copy?.label ?? job.id}</div>
                        <div className="ops-path-good muted">{copy?.what ?? job.id}</div>
                      </td>
                      <td>
                        <code className="ops-cron-schedule">{job.schedule}</code>
                        <div className="ops-path-good muted">UTC</div>
                      </td>
                      <td>
                        <span className={cronStatusClass(job.status)}>
                          {CRON_STATUS_LABEL[job.status]}
                        </span>
                        {job.last_exit_code != null && job.last_exit_code !== 0 ? (
                          <div className="ops-path-good muted">exit {job.last_exit_code}</div>
                        ) : null}
                      </td>
                      <td title={when ?? undefined}>{fmtWhen(when)}</td>
                      <td className="ops-num">{fmtDuration(job.last_duration_s)}</td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        )}
      </article>

      <article className="config-field-card config-field-card--wide">
        <header className="config-field-header">
          <span className="config-field-label">How fast are the important screens</span>
        </header>
        <Guide
          why="These are the taps learners feel. If they stay slow, adding more API copies rarely helps — the work itself is slow."
          good="Dictionary and finish-lesson: typical (p50) under 250 ms. Start-lesson can be slower."
          bad="The slower 5% (p95) stays over 1 second for lookup or finish, or several seconds for start-lesson, after people have used the app."
        />
        <p className="ops-table-legend muted">
          Based on the last 200 hits of each screen on this server. <strong>n</strong> is how
          many samples we have (0 means nobody hit it since deploy — not a problem).{' '}
          <strong>Typical</strong> is the middle request. <strong>Slower 5%</strong> is what a
          somewhat unlucky learner felt. <strong>Worst</strong> is the slowest in that window.
        </p>
        <div className="table-wrap">
          <table className="data-table">
            <thead>
              <tr>
                <th>Screen</th>
                <th>What it is</th>
                <th className="ops-num">Samples</th>
                <th className="ops-num">Typical</th>
                <th className="ops-num">Slower 5%</th>
                <th className="ops-num">Worst</th>
              </tr>
            </thead>
            <tbody>
              {hotPaths.map(([path, stats]) => {
                const copy = HOT_PATH_COPY[path]
                const tone = hotPathTone(path, stats)
                return (
                  <tr key={path} className={tone || undefined}>
                    <td>
                      <div className="ops-path-label">{copy?.label ?? path}</div>
                      {copy ? <div className="ops-path-good muted">{copy.good}</div> : null}
                    </td>
                    <td>{copy?.what ?? path}</td>
                    <td className="ops-num">{fmt(stats.n)}</td>
                    <td className="ops-num">{fmtMs(stats.p50_ms)}</td>
                    <td className="ops-num">{fmtMs(stats.p95_ms)}</td>
                    <td className="ops-num">{fmtMs(stats.max_ms)}</td>
                  </tr>
                )
              })}
            </tbody>
          </table>
        </div>
      </article>
    </div>
  )
}
