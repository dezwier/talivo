import { useMemo, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Bar, Line, Pie } from 'react-chartjs-2'
import { apiFetch } from '../../lib/api'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  cumulativeCounts,
  fillBuckets,
  formatISODate,
  LINE_CHART_DEFAULT_FROM,
} from '../../lib/dateBuckets'
import { chartTheme } from '../../lib/chartTheme'

type ConceptsResponse = { buckets: { date: string; count: number }[] }
type LangRow = { language_code: string; language_name: string; count: number }
type LangResponse = { rows: LangRow[] }
type EntryKind = 'word' | 'phrase' | 'sentence'
type AnalyticsScope = 'card' | 'lemma'
type EntryKindRow = { entry_kind: EntryKind; count: number }
type EntryKindDistributionResponse = { rows: EntryKindRow[] }

const ENTRY_KIND_OPTIONS: { value: EntryKind; label: string }[] = [
  { value: 'word', label: 'Word' },
  { value: 'phrase', label: 'Phrase' },
  { value: 'sentence', label: 'Sentence' },
]

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed to load'
}

export function AnalyticsTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [scope, setScope] = useState<AnalyticsScope>('card')
  const [lineCumulative, setLineCumulative] = useState(true)
  const [entryKinds, setEntryKinds] = useState<EntryKind[]>(() =>
    ENTRY_KIND_OPTIONS.map((option) => option.value),
  )
  const sortedEntryKinds = useMemo(() => [...entryKinds].sort(), [entryKinds])
  const sortedEntryKindsKey = sortedEntryKinds.join(',')
  const hasSelectedEntryKinds = entryKinds.length > 0

  const lineQuery = useQuery({
    queryKey: adminQueryKeys.conceptsOverTime(from, to, scope, sortedEntryKindsKey),
    enabled: hasSelectedEntryKinds,
    queryFn: async () => {
      const q = new URLSearchParams({ from, to, scope })
      for (const kind of sortedEntryKinds) {
        q.append('entry_kind', kind)
      }
      const data = await apiFetch<ConceptsResponse>(
        `/api/v1/admin/analytics/concepts-over-time?${q.toString()}`,
      )
      return fillBuckets(from, to, data.buckets)
    },
  })

  const pieQuery = useQuery({
    queryKey: adminQueryKeys.entryKindDistribution(from, to, scope, sortedEntryKindsKey),
    enabled: hasSelectedEntryKinds,
    queryFn: async () => {
      const q = new URLSearchParams({ from, to, scope })
      for (const kind of sortedEntryKinds) {
        q.append('entry_kind', kind)
      }
      return apiFetch<EntryKindDistributionResponse>(
        `/api/v1/admin/analytics/entry-kind-distribution?${q.toString()}`,
      )
    },
  })

  const barQuery = useQuery({
    queryKey: adminQueryKeys.lemmasByLanguage(scope),
    queryFn: async () => {
      const q = new URLSearchParams({ scope })
      const data = await apiFetch<LangResponse>(`/api/v1/admin/analytics/lemmas-by-language?${q.toString()}`)
      return data.rows
    },
  })

  const langs = barQuery.data ?? []
  const lineLoading = lineQuery.isPending
  const barLoading = barQuery.isPending
  const pieLoading = pieQuery.isPending
  const lineErr = lineQuery.isError ? errMessage(lineQuery.error) : null
  const barErr = barQuery.isError ? errMessage(barQuery.error) : null
  const pieErr = pieQuery.isError ? errMessage(pieQuery.error) : null

  const lineData = useMemo(() => {
    const concepts = hasSelectedEntryKinds ? (lineQuery.data ?? []) : []
    const labels = concepts.map((b) => b.date)
    const daily = concepts.map((b) => b.count)
    const data = lineCumulative ? cumulativeCounts(daily) : daily
    const itemLabel = scope === 'card' ? 'Cards' : 'Lemmas'
    return {
      labels,
      datasets: [
        {
          label: lineCumulative ? `Cumulative ${itemLabel.toLowerCase()}` : `${itemLabel} per day`,
          data,
          borderColor: chartTheme.line.borderColor,
          backgroundColor: chartTheme.line.backgroundColor,
          tension: 0.15,
          fill: true,
        },
      ],
    }
  }, [hasSelectedEntryKinds, lineQuery.data, lineCumulative, scope])

  const barData = {
    labels: langs.map((r) => r.language_name || r.language_code),
    datasets: [
      {
        label: scope === 'card' ? 'Cards' : 'Lemmas',
        data: langs.map((r) => r.count),
        backgroundColor: chartTheme.barGreen,
      },
    ],
  }

  const pieData = useMemo(() => {
    const rows = pieQuery.data?.rows ?? []
    const countByKind = new Map<EntryKind, number>()
    for (const row of rows) {
      countByKind.set(row.entry_kind, row.count)
    }

    return {
      labels: ENTRY_KIND_OPTIONS.map((option) => option.label),
      datasets: [
        {
          label: scope === 'card' ? 'Cards' : 'Lemmas',
          data: ENTRY_KIND_OPTIONS.map((option) => countByKind.get(option.value) ?? 0),
          backgroundColor: [
            chartTheme.entryKindPie.word,
            chartTheme.entryKindPie.phrase,
            chartTheme.entryKindPie.sentence,
          ],
          borderColor: chartTheme.entryKindPie.border,
          borderWidth: 1,
        },
      ],
    }
  }, [pieQuery.data, scope])

  function toggleEntryKind(kind: EntryKind, checked: boolean) {
    setEntryKinds((current) => {
      if (checked) {
        if (current.includes(kind)) return current
        return [...current, kind]
      }
      return current.filter((value) => value !== kind)
    })
  }

  return (
    <div className="analytics learn-layout">
      <aside className="panel learn-filters-sidebar">
        <h2>Filters</h2>
        <div className="learn-filters-stack">
          <div className="learn-filter-field">
            <span>Level</span>
            <div className="scope-toggle" role="group" aria-label="Analytics level">
              <button
                type="button"
                className={scope === 'card' ? 'scope-toggle-btn active' : 'scope-toggle-btn'}
                aria-pressed={scope === 'card'}
                onClick={() => setScope('card')}
              >
                Card
              </button>
              <button
                type="button"
                className={scope === 'lemma' ? 'scope-toggle-btn active' : 'scope-toggle-btn'}
                aria-pressed={scope === 'lemma'}
                onClick={() => setScope('lemma')}
              >
                Lemma
              </button>
            </div>
          </div>
          <div className="learn-filter-field">
            <span>From</span>
            <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} />
          </div>
          <div className="learn-filter-field">
            <span>To</span>
            <input type="date" value={to} onChange={(e) => setTo(e.target.value)} />
          </div>
          <fieldset className="learn-filter-field entry-kind-filter-group">
            <legend>Entry type</legend>
            {ENTRY_KIND_OPTIONS.map((option) => (
              <label key={option.value} className="entry-kind-filter-option">
                <input
                  type="checkbox"
                  checked={entryKinds.includes(option.value)}
                  onChange={(e) => toggleEntryKind(option.value, e.target.checked)}
                />
                {option.label}
              </label>
            ))}
          </fieldset>
        </div>
      </aside>

      <div className="learn-charts-main">
        <section className="panel">
          <div className="chart-panel-header">
            <div className="chart-panel-header-text">
              <h2>{scope === 'card' ? 'Cards over time' : 'Lemmas over time'}</h2>
              <p className="muted">
                New {scope === 'card' ? 'cards' : 'lemmas'} per day, or a running total.
              </p>
            </div>
            <button type="button" className="btn" onClick={() => void lineQuery.refetch()}>
              Refresh
            </button>
          </div>
          <div className="chart-panel-controls">
            <label>
              <input
                type="checkbox"
                checked={lineCumulative}
                onChange={(e) => setLineCumulative(e.target.checked)}
              />
              Cumulative
            </label>
          </div>
          <div className="chart-wrap">
            {!hasSelectedEntryKinds ? (
              <div className="chart-loading">
                <p className="muted">Select at least one entry type.</p>
              </div>
            ) : lineLoading ? (
              <div className="chart-loading">
                <p className="muted">Loading…</p>
              </div>
            ) : lineErr ? (
              <div className="chart-loading">
                <p className="error">{lineErr}</p>
              </div>
            ) : (
              <Line
                data={lineData}
                options={{
                  responsive: true,
                  maintainAspectRatio: false,
                  plugins: {
                    legend: { display: false },
                  },
                  scales: {
                    x: { grid: { display: false } },
                    y: { beginAtZero: true, grid: { display: false } },
                  },
                }}
              />
            )}
          </div>
        </section>

        <section className="panel">
          <div className="chart-panel-header">
            <div className="chart-panel-header-text">
              <h2>{scope === 'card' ? 'Cards by language' : 'Lemmas by language'}</h2>
              <p className="muted">
                {scope === 'card'
                  ? 'Distinct card counts per language.'
                  : 'Lemma counts per language.'}
              </p>
            </div>
            <button type="button" className="btn" onClick={() => void barQuery.refetch()}>
              Refresh
            </button>
          </div>
          <div className="chart-wrap">
            {barLoading ? (
              <div className="chart-loading">
                <p className="muted">Loading…</p>
              </div>
            ) : barErr ? (
              <div className="chart-loading">
                <p className="error">{barErr}</p>
              </div>
            ) : (
              <Bar
                data={barData}
                options={{
                  responsive: true,
                  maintainAspectRatio: false,
                  plugins: {
                    legend: { display: false },
                  },
                  scales: {
                    x: { grid: { display: false } },
                    y: { beginAtZero: true, grid: { display: false } },
                  },
                }}
              />
            )}
          </div>
        </section>

        <section className="panel">
          <div className="chart-panel-header">
            <div className="chart-panel-header-text">
              <h2>Entry kind distribution</h2>
              <p className="muted">
                Share of {scope === 'card' ? 'cards' : 'lemmas'} by entry kind for the selected
                date range.
              </p>
            </div>
            <button type="button" className="btn" onClick={() => void pieQuery.refetch()}>
              Refresh
            </button>
          </div>
          <div className="chart-wrap chart-wrap-half">
            {!hasSelectedEntryKinds ? (
              <div className="chart-loading">
                <p className="muted">Select at least one entry type.</p>
              </div>
            ) : pieLoading ? (
              <div className="chart-loading">
                <p className="muted">Loading…</p>
              </div>
            ) : pieErr ? (
              <div className="chart-loading">
                <p className="error">{pieErr}</p>
              </div>
            ) : (
              <Pie
                data={pieData}
                options={{
                  responsive: true,
                  maintainAspectRatio: false,
                  plugins: {
                    legend: {
                      position: 'right',
                    },
                  },
                }}
              />
            )}
          </div>
        </section>
      </div>
    </div>
  )
}
