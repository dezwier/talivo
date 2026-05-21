import { useEffect, useMemo, useRef, useState } from 'react'
import {
  cancelCronRun,
  getCronRun,
  getCronRunLogs,
  startCronRun,
  type AdminCronJobType,
  type AdminCronRunFilters,
  type AdminCronRunResponse,
  type AdminCronRunStatus,
} from '../../lib/contracts/adminCronRunContract'
import { MultiSelectDropdown } from '../../components/MultiSelectDropdown'

const JOBS: {
  type: AdminCronJobType
  label: string
  note?: string
  showLanguagePicker?: boolean
}[] = [
  {
    type: 'image_prefill',
    label: 'Image prefill',
    note: 'Skips concepts that already have an image.',
  },
  {
    type: 'lemma_prefill',
    label: 'Lemma prefill',
    note: 'Only fills missing/incomplete lemmas; never overwrites complete ones.',
    showLanguagePicker: true,
  },
  {
    type: 'grammar_breakdown_prefill',
    label: 'Grammar breakdown',
    note: 'Only creates missing breakdown rows; never overwrites existing ones.',
    showLanguagePicker: true,
  },
]

const ACTIVE_STATUSES = new Set<AdminCronRunStatus>(['pending', 'running'])

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Request failed'
}

function statusClass(status: AdminCronRunStatus): string {
  switch (status) {
    case 'running':
    case 'pending':
      return 'cron-status-running'
    case 'completed':
      return 'cron-status-completed'
    case 'cancelled':
      return 'cron-status-cancelled'
    case 'failed':
      return 'cron-status-failed'
    default:
      return ''
  }
}

type ConceptCronPanelProps = {
  filters: AdminCronRunFilters
  dimLanguages: { language_code: string; language_name: string }[]
  dimLoading: boolean
}

export function ConceptCronPanel({ filters, dimLanguages, dimLoading }: ConceptCronPanelProps) {
  const [maxItemsByJob, setMaxItemsByJob] = useState<Record<AdminCronJobType, number>>({
    image_prefill: 100,
    lemma_prefill: 100,
    grammar_breakdown_prefill: 100,
  })
  const [prefillLanguagesByJob, setPrefillLanguagesByJob] = useState<
    Record<'lemma_prefill' | 'grammar_breakdown_prefill', string[]>
  >({
    lemma_prefill: [],
    grammar_breakdown_prefill: [],
  })
  const [activeByJob, setActiveByJob] = useState<Partial<Record<AdminCronJobType, AdminCronRunResponse>>>(
    {},
  )
  const [focusedRun, setFocusedRun] = useState<AdminCronRunResponse | null>(null)
  const [logLines, setLogLines] = useState<string[]>([])
  const [logCursor, setLogCursor] = useState(0)
  const [panelErr, setPanelErr] = useState<string | null>(null)
  const [startingJob, setStartingJob] = useState<AdminCronJobType | null>(null)
  const [cancelling, setCancelling] = useState(false)
  const logRef = useRef<HTMLPreElement>(null)

  const languageOptions = useMemo(
    () =>
      dimLanguages.map((lang) => ({
        value: lang.language_code,
        label: `${lang.language_name} (${lang.language_code})`,
      })),
    [dimLanguages],
  )

  const focusedRunId = focusedRun?.id ?? null
  const focusedStatus = focusedRun?.status ?? null
  const focusedActive =
    focusedStatus != null && ACTIVE_STATUSES.has(focusedStatus)

  useEffect(() => {
    if (focusedRunId == null || !focusedActive) return undefined
    let cancelled = false

    async function poll() {
      try {
        const [run, logs] = await Promise.all([
          getCronRun(focusedRunId),
          getCronRunLogs(focusedRunId, logCursor),
        ])
        if (cancelled) return
        setFocusedRun(run)
        setActiveByJob((prev) => ({ ...prev, [run.job_type]: run }))
        if (logs.lines.length > 0) {
          setLogLines((prev) => [...prev, ...logs.lines])
          setLogCursor(logs.cursor)
        }
        if (!ACTIVE_STATUSES.has(logs.status)) {
          setActiveByJob((prev) => {
            const next = { ...prev }
            if (next[run.job_type]?.id === run.id) {
              delete next[run.job_type]
            }
            return next
          })
        }
      } catch (e: unknown) {
        if (!cancelled) setPanelErr(errMessage(e))
      }
    }

    void poll()
    const timer = window.setInterval(() => void poll(), 1500)
    return () => {
      cancelled = true
      window.clearInterval(timer)
    }
  }, [focusedRunId, focusedActive, logCursor])

  useEffect(() => {
    if (logRef.current) {
      logRef.current.scrollTop = logRef.current.scrollHeight
    }
  }, [logLines])

  const matchedCount = focusedRun?.matched_concept_count

  function matchedCountLabel(jobType: AdminCronJobType): string {
    const count = matchedCount ?? '—'
    switch (jobType) {
      case 'image_prefill':
        return `${count} concepts without images`
      case 'lemma_prefill':
        return `${count} lemma candidates`
      case 'grammar_breakdown_prefill':
        return `${count} breakdown candidates`
      default:
        return `${count} matched`
    }
  }

  async function onStart(jobType: AdminCronJobType) {
    setPanelErr(null)
    setStartingJob(jobType)
    try {
      const prefillLanguages =
        jobType === 'lemma_prefill' || jobType === 'grammar_breakdown_prefill'
          ? prefillLanguagesByJob[jobType]
          : undefined
      const run = await startCronRun({
        jobType,
        maxItems: maxItemsByJob[jobType],
        filters,
        prefillLanguages,
      })
      setActiveByJob((prev) => ({ ...prev, [jobType]: run }))
      setFocusedRun(run)
      setLogLines([])
      setLogCursor(0)
    } catch (e: unknown) {
      setPanelErr(errMessage(e))
    } finally {
      setStartingJob(null)
    }
  }

  async function onCancel() {
    if (!focusedRun) return
    setCancelling(true)
    setPanelErr(null)
    try {
      const run = await cancelCronRun(focusedRun.id)
      setFocusedRun(run)
      setActiveByJob((prev) => ({ ...prev, [run.job_type]: run }))
    } catch (e: unknown) {
      setPanelErr(errMessage(e))
    } finally {
      setCancelling(false)
    }
  }

  const filterSummary = useMemo(() => {
    const parts: string[] = [`${filters.from} → ${filters.to}`]
    if (filters.entryKinds.length) parts.push(`entry: ${filters.entryKinds.join(', ')}`)
    if (filters.cefrLevels.length) parts.push(`CEFR: ${filters.cefrLevels.join(', ')}`)
    if (filters.wordTypes.length) parts.push(`word type: ${filters.wordTypes.join(', ')}`)
    if (filters.languages.length) parts.push(`table lemma lang: ${filters.languages.join(', ')}`)
    if (filters.topicIds.length) parts.push(`topics: ${filters.topicIds.length} selected`)
    if (filters.hasImage.length) parts.push(`has image: ${filters.hasImage.join(', ')}`)
    if (filters.topicVisibility.length) {
      parts.push(`topic visibility: ${filters.topicVisibility.join(', ')}`)
    }
    if (filters.userId.trim()) parts.push(`user_id=${filters.userId.trim()}`)
    if (filters.termContains.trim()) parts.push(`term contains "${filters.termContains.trim()}"`)
    if (filters.descriptionContains.trim()) {
      parts.push(`description contains "${filters.descriptionContains.trim()}"`)
    }
    return parts.join(' · ')
  }, [filters])

  return (
    <section className="concept-cron-panel">
      <div className="chart-panel-header">
        <div className="chart-panel-header-text">
          <h3>Prefill jobs</h3>
          <p className="muted">
            Run image, lemma, or grammar-breakdown prefill on all concepts matching the filters
            above (not just this page).
          </p>
          <p className="muted concept-cron-filter-summary">{filterSummary}</p>
        </div>
      </div>

      <div className="concept-cron-jobs">
        {JOBS.map((job) => {
          const active = activeByJob[job.type]
          const isRunning = active != null && ACTIVE_STATUSES.has(active.status)
          const isStarting = startingJob === job.type
          return (
            <div key={job.type} className="concept-cron-job-row">
              <div className="concept-cron-job-main">
                <span className="concept-cron-job-label">{job.label}</span>
                {job.note && <span className="muted concept-cron-job-note">{job.note}</span>}
              </div>
              {job.showLanguagePicker && (
                <MultiSelectDropdown
                  title="Prefill languages"
                  loading={dimLoading}
                  emptyText="No languages"
                  allSummary="All languages"
                  options={languageOptions}
                  selected={
                    job.type === 'lemma_prefill' || job.type === 'grammar_breakdown_prefill'
                      ? prefillLanguagesByJob[job.type]
                      : []
                  }
                  onChange={(values) => {
                    if (job.type !== 'lemma_prefill' && job.type !== 'grammar_breakdown_prefill') {
                      return
                    }
                    setPrefillLanguagesByJob((prev) => ({
                      ...prev,
                      [job.type]: values,
                    }))
                  }}
                />
              )}
              <label className="concept-cron-max-items">
                <span>Max</span>
                <input
                  type="number"
                  min={1}
                  max={10000}
                  value={maxItemsByJob[job.type]}
                  disabled={isRunning || isStarting}
                  onChange={(e) => {
                    const value = Number(e.target.value)
                    if (!Number.isFinite(value)) return
                    setMaxItemsByJob((prev) => ({
                      ...prev,
                      [job.type]: Math.max(1, Math.min(10000, Math.trunc(value))),
                    }))
                  }}
                />
              </label>
              <button
                type="button"
                className="btn-sm"
                disabled={isRunning || isStarting}
                onClick={() => void onStart(job.type)}
              >
                {isStarting ? 'Starting…' : isRunning ? 'Running…' : 'Run'}
              </button>
            </div>
          )
        })}
      </div>

      {panelErr && <p className="error">{panelErr}</p>}

      {focusedRun && (
        <div className="concept-cron-log-panel">
          <div className="concept-cron-log-header">
            <span className={`concept-cron-status ${statusClass(focusedRun.status)}`}>
              {focusedRun.status}
            </span>
            <span className="muted">
              {focusedRun.job_type.replace(/_/g, ' ')} · matched {matchedCountLabel(focusedRun.job_type)}
            </span>
            {focusedActive && (
              <button
                type="button"
                className="btn-sm btn-danger"
                disabled={cancelling}
                onClick={() => void onCancel()}
              >
                {cancelling ? 'Cancelling…' : 'Cancel'}
              </button>
            )}
          </div>
          <pre ref={logRef} className="concept-cron-log-output">
            {logLines.length > 0 ? logLines.join('\n') : 'Waiting for log output…'}
          </pre>
        </div>
      )}
    </section>
  )
}
