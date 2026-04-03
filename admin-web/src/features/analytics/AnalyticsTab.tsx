import { useMemo, useState } from 'react'
import { useQuery } from '@tanstack/react-query'
import { Line, Bar } from 'react-chartjs-2'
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

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed to load'
}

export function AnalyticsTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [lineCumulative, setLineCumulative] = useState(true)

  const lineQuery = useQuery({
    queryKey: adminQueryKeys.conceptsOverTime(from, to),
    queryFn: async () => {
      const q = new URLSearchParams({ from, to })
      const data = await apiFetch<ConceptsResponse>(
        `/api/v1/admin/analytics/concepts-over-time?${q.toString()}`,
      )
      return fillBuckets(from, to, data.buckets)
    },
  })

  const barQuery = useQuery({
    queryKey: adminQueryKeys.lemmasByLanguage(),
    queryFn: async () => {
      const data = await apiFetch<LangResponse>('/api/v1/admin/analytics/lemmas-by-language')
      return data.rows
    },
  })

  const langs = barQuery.data ?? []
  const lineLoading = lineQuery.isPending
  const barLoading = barQuery.isPending
  const lineErr = lineQuery.isError ? errMessage(lineQuery.error) : null
  const barErr = barQuery.isError ? errMessage(barQuery.error) : null

  const lineData = useMemo(() => {
    const concepts = lineQuery.data ?? []
    const labels = concepts.map((b) => b.date)
    const daily = concepts.map((b) => b.count)
    const data = lineCumulative ? cumulativeCounts(daily) : daily
    return {
      labels,
      datasets: [
        {
          label: lineCumulative ? 'Cumulative cards' : 'Cards per day',
          data,
          borderColor: chartTheme.lineBlue.borderColor,
          backgroundColor: chartTheme.lineBlue.backgroundColor,
          tension: 0.15,
          fill: true,
        },
      ],
    }
  }, [lineQuery.data, lineCumulative])

  const barData = {
    labels: langs.map((r) => r.language_name || r.language_code),
    datasets: [
      {
        label: 'Lemmas',
        data: langs.map((r) => r.count),
        backgroundColor: chartTheme.barGreen,
      },
    ],
  }

  return (
    <div className="analytics learn-layout">
      <aside className="panel learn-filters-sidebar">
        <h2>Filters</h2>
        <div className="learn-filters-stack">
          <div className="learn-filter-field">
            <span>From</span>
            <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} />
          </div>
          <div className="learn-filter-field">
            <span>To</span>
            <input type="date" value={to} onChange={(e) => setTo(e.target.value)} />
          </div>
        </div>
      </aside>

      <div className="learn-charts-main">
        <section className="panel">
          <div className="chart-panel-header">
            <div className="chart-panel-header-text">
              <h2>Cards over time</h2>
              <p className="muted">New cards per day, or a running total.</p>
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
            {lineLoading ? (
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
              <h2>Lemmas by language</h2>
              <p className="muted">Lemma counts per language.</p>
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
      </div>
    </div>
  )
}
