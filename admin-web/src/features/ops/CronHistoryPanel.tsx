import { useLayoutEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { useQuery } from '@tanstack/react-query'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  fetchAdminOpsCronHistory,
  type AdminOpsCronHistoryJob,
  type AdminOpsCronHistoryStatus,
  type AdminOpsCronRun,
} from '../../lib/contracts/adminOpsContract'
import { sortedCronJobIds } from '../config/cronJobsDraft'
import {
  cronRunFailed,
  cronRunPartial,
  CRON_TICK_TIP_MARGIN,
  CRON_TICK_TIP_MAX_WIDTH_PX,
  placeCronTickTip,
  readVisualViewport,
} from './cronHistoryHelpers'

const CRON_COPY: Record<string, { label: string; what: string }> = {
  notifications: {
    label: 'Notifications',
    what: 'Cards-due and daily reminder pushes.',
  },
  trophies: {
    label: 'Trophies',
    what: 'Awards trophies that became due.',
  },
  image_prefill: {
    label: 'Image prefill',
    what: 'Generates missing concept images.',
  },
  lemma_prefill: {
    label: 'Lemma prefill',
    what: 'Fills missing lemmas on a small daily batch.',
  },
  grammar_breakdown_prefill: {
    label: 'Grammar breakdowns',
    what: 'Prefills grammar breakdowns.',
  },
  grammar_import: {
    label: 'Grammar import',
    what: 'Imports native–learning grammar catalogs from YAML.',
  },
  grammar_catalog: {
    label: 'Grammar catalog',
    what: 'Generates native–learning grammar catalogs.',
  },
  grammar_articles: {
    label: 'Grammar articles',
    what: 'Generates grammar articles.',
  },
  grammar_article_quiz: {
    label: 'Grammar article quiz',
    what: 'Generates quizzes for grammar articles.',
  },
  grammar_tag_lemmas: {
    label: 'Grammar tags',
    what: 'Tags lemmas with grammar features.',
  },
}

const STATUS_LABEL: Record<AdminOpsCronHistoryStatus, string> = {
  ok: 'OK',
  partial: 'Partial',
  running: 'Running',
  failed: 'Failed',
  never: 'Never',
}

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed'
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

function statusClass(status: AdminOpsCronHistoryStatus): string {
  if (status === 'ok') return 'ops-cron-status ops-cron-status--ok'
  if (status === 'partial' || status === 'running') {
    return 'ops-cron-status ops-cron-status--watch'
  }
  if (status === 'failed') return 'ops-cron-status ops-cron-status--bad'
  return 'ops-cron-status'
}

function tickClass(run: AdminOpsCronRun): string {
  if (run.finished_at == null) return 'ops-cron-tick ops-cron-tick--running'
  if (cronRunFailed(run)) return 'ops-cron-tick ops-cron-tick--bad'
  if (cronRunPartial(run)) return 'ops-cron-tick ops-cron-tick--partial'
  return 'ops-cron-tick ops-cron-tick--ok'
}

function tickTitle(run: AdminOpsCronRun): string {
  const when = new Date(run.started_at).toLocaleString()
  let head: string
  if (run.finished_at == null) head = `${when} — running`
  else if (cronRunFailed(run)) {
    head = `${when} — failed exit ${run.exit_code} (${fmtDuration(run.duration_s)})`
  } else if (cronRunPartial(run)) {
    head = `${when} — partial, some items skipped (${fmtDuration(run.duration_s)})`
  } else head = `${when} — ok (${fmtDuration(run.duration_s)})`
  const summary = run.summary?.trim()
  return summary ? `${head}\n${summary}` : head
}

function CronTick({ run }: { run: AdminOpsCronRun }) {
  const tickRef = useRef<HTMLSpanElement>(null)
  const tipRef = useRef<HTMLSpanElement>(null)
  const [open, setOpen] = useState(false)
  const [coords, setCoords] = useState<{ top: number; left: number; maxWidth: number } | null>(
    null,
  )
  const title = tickTitle(run)

  useLayoutEffect(() => {
    if (!open) {
      setCoords(null)
      return
    }
    const place = () => {
      const tick = tickRef.current
      const tip = tipRef.current
      if (!tick || !tip) return
      const viewport = readVisualViewport()
      const maxWidth = Math.max(
        1,
        Math.min(CRON_TICK_TIP_MAX_WIDTH_PX, viewport.width - CRON_TICK_TIP_MARGIN * 2),
      )
      tip.style.maxWidth = `${maxWidth}px`
      const next = placeCronTickTip(
        tick.getBoundingClientRect(),
        { width: tip.offsetWidth, height: tip.offsetHeight },
        viewport,
      )
      setCoords(next)
    }
    place()
    window.addEventListener('scroll', place, true)
    window.addEventListener('resize', place)
    window.visualViewport?.addEventListener('resize', place)
    window.visualViewport?.addEventListener('scroll', place)
    return () => {
      window.removeEventListener('scroll', place, true)
      window.removeEventListener('resize', place)
      window.visualViewport?.removeEventListener('resize', place)
      window.visualViewport?.removeEventListener('scroll', place)
    }
  }, [open, title])

  return (
    <span
      ref={tickRef}
      className={tickClass(run)}
      tabIndex={0}
      aria-label={title}
      onMouseEnter={() => setOpen(true)}
      onMouseLeave={() => setOpen(false)}
      onFocus={() => setOpen(true)}
      onBlur={() => setOpen(false)}
    >
      {open &&
        createPortal(
          <span
            ref={tipRef}
            className="ops-cron-tick-tip ops-cron-tick-tip--portal"
            role="tooltip"
            style={
              coords
                ? { top: coords.top, left: coords.left, maxWidth: coords.maxWidth }
                : { top: 0, left: 0, visibility: 'hidden' }
            }
          >
            {title}
          </span>,
          document.body,
        )}
    </span>
  )
}

function CronJobCard({ job }: { job: AdminOpsCronHistoryJob }) {
  const copy = CRON_COPY[job.id]
  const when = job.last_finished_at ?? job.last_started_at
  const ticks = [...job.runs].slice(0, 48).reverse()

  return (
    <article className="ops-cron-card">
      <header className="config-field-header">
        <div>
          <div className="ops-path-label">{copy?.label ?? job.id}</div>
          <div className="ops-path-good muted">{copy?.what ?? job.id}</div>
        </div>
        <span className={statusClass(job.status)}>{STATUS_LABEL[job.status]}</span>
      </header>
      <div className="ops-cron-meta muted">
        <code className="ops-cron-schedule">{job.schedule}</code>
        <span>Last {fmtWhen(when)}</span>
        <span>{fmtDuration(job.last_duration_s)}</span>
        <span>
          7d {job.ok_n} ok
          {job.partial_n > 0 ? ` / ${job.partial_n} partial` : ''} / {job.fail_n} failed
        </span>
      </div>
      {ticks.length === 0 ? (
        <p className="ops-cron-empty muted">No runs recorded in the last 7 days.</p>
      ) : (
        <div className="ops-cron-ticks" aria-label={`Recent runs for ${job.id}`}>
          {ticks.map((run) => (
            <CronTick key={run.id} run={run} />
          ))}
        </div>
      )}
    </article>
  )
}

export function CronHistoryPanel() {
  const { data, isLoading, error, isFetching } = useQuery({
    queryKey: adminQueryKeys.opsCronHistory(),
    queryFn: fetchAdminOpsCronHistory,
    refetchInterval: 30_000,
  })

  if (isLoading) {
    return (
      <article className="config-field-card config-field-card--wide">
        <p className="muted">Loading scheduled job history…</p>
      </article>
    )
  }

  if (error || !data) {
    return (
      <article className="config-field-card config-field-card--wide">
        <div className="config-alert config-alert--error" role="alert">
          {errMessage(error)}
        </div>
      </article>
    )
  }

  const order = sortedCronJobIds(data.jobs.map((job) => job.id))
  const byId = new Map(data.jobs.map((job) => [job.id, job]))
  const enabled = order
    .map((id) => byId.get(id))
    .filter((job): job is AdminOpsCronHistoryJob => job != null && job.enabled)
  const failed = enabled.filter((job) => job.status === 'failed').length
  const partial = enabled.filter((job) => job.status === 'partial').length
  const badgeClass =
    failed > 0 ? 'ops-badge-bad' : partial > 0 ? 'ops-badge-watch' : 'config-badge--default'
  let badgeLabel = 'On'
  if (failed > 0) badgeLabel = `${failed} failed`
  else if (partial > 0) badgeLabel = `${partial} partial`

  return (
    <article className="config-field-card config-field-card--wide">
      <header className="config-field-header">
        <span className="config-field-label">Scheduled jobs (7 days)</span>
        <span className={`config-badge ${badgeClass}`}>
          {isFetching ? 'Refreshing…' : badgeLabel}
        </span>
      </header>
      <p className="ops-table-legend muted">
        Only jobs that are currently on. Each tick is one run (green ok, amber partial when the
        job finished but skipped some items, red failed when the job itself died). Hover for the
        time, language pairs, and levels. Turn jobs on or off in Config. This list is not the
        cheap live snapshot above.
      </p>
      {enabled.length === 0 ? (
        <p className="muted">No scheduled jobs are on right now.</p>
      ) : (
        <div className="ops-cron-grid">
          {enabled.map((job) => (
            <CronJobCard key={job.id} job={job} />
          ))}
        </div>
      )}
    </article>
  )
}
