import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  Chart as ChartJS,
  CategoryScale,
  LinearScale,
  PointElement,
  LineElement,
  BarElement,
  Title,
  Tooltip,
  Legend,
} from 'chart.js'
import { Line, Bar } from 'react-chartjs-2'
import { apiFetch } from '../../lib/api'

ChartJS.register(
  CategoryScale,
  LinearScale,
  PointElement,
  LineElement,
  BarElement,
  Title,
  Tooltip,
  Legend,
)

/** Default start date for “Cards over time” (first day shown / requested). */
const LINE_CHART_DEFAULT_FROM = '2025-12-01'

type DailyBucket = { date: string; count: number }
type ConceptsResponse = { buckets: DailyBucket[] }
type LangRow = { language_code: string; language_name: string; count: number }
type LangResponse = { rows: LangRow[] }

function addDays(d: Date, n: number): Date {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

function formatISODate(d: Date): string {
  return d.toISOString().slice(0, 10)
}

/** Ensure every calendar day in [from, to] has a bucket (0 if missing). */
function fillBuckets(fromStr: string, toStr: string, buckets: DailyBucket[]): DailyBucket[] {
  const byDate = new Map(buckets.map((b) => [b.date, b.count]))
  const start = new Date(fromStr + 'T00:00:00.000Z')
  const end = new Date(toStr + 'T00:00:00.000Z')
  const out: DailyBucket[] = []
  for (let d = new Date(start); d <= end; d = addDays(d, 1)) {
    const key = formatISODate(d)
    out.push({ date: key, count: byDate.get(key) ?? 0 })
  }
  return out
}

/** Running total over the same ordered buckets (cumulative within the selected range). */
function cumulativeCounts(daily: number[]): number[] {
  let sum = 0
  return daily.map((c) => {
    sum += c
    return sum
  })
}

export function AnalyticsTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [lineLoading, setLineLoading] = useState(true)
  const [barLoading, setBarLoading] = useState(true)
  const [lineErr, setLineErr] = useState<string | null>(null)
  const [barErr, setBarErr] = useState<string | null>(null)
  const [concepts, setConcepts] = useState<DailyBucket[]>([])
  const [langs, setLangs] = useState<LangRow[]>([])
  const [lineCumulative, setLineCumulative] = useState(true)

  const loadLine = useCallback(async () => {
    setLineLoading(true)
    setLineErr(null)
    try {
      const q = new URLSearchParams({ from, to })
      const data = await apiFetch<ConceptsResponse>(
        `/api/v1/admin/analytics/concepts-over-time?${q.toString()}`,
      )
      setConcepts(fillBuckets(from, to, data.buckets))
    } catch (e) {
      setLineErr(e instanceof Error ? e.message : 'Failed to load')
      setConcepts([])
    } finally {
      setLineLoading(false)
    }
  }, [from, to])

  const loadBar = useCallback(async () => {
    setBarLoading(true)
    setBarErr(null)
    try {
      const data = await apiFetch<LangResponse>('/api/v1/admin/analytics/lemmas-by-language')
      setLangs(data.rows)
    } catch (e) {
      setBarErr(e instanceof Error ? e.message : 'Failed to load')
      setLangs([])
    } finally {
      setBarLoading(false)
    }
  }, [])

  useEffect(() => {
    void loadLine()
  }, [loadLine])

  useEffect(() => {
    void loadBar()
  }, [loadBar])

  const lineData = useMemo(() => {
    const labels = concepts.map((b) => b.date)
    const daily = concepts.map((b) => b.count)
    const data = lineCumulative ? cumulativeCounts(daily) : daily
    return {
      labels,
      datasets: [
        {
          label: lineCumulative ? 'Cumulative cards' : 'Cards per day',
          data,
          borderColor: 'rgb(59, 130, 246)',
          backgroundColor: 'rgba(59, 130, 246, 0.15)',
          tension: 0.15,
          fill: true,
        },
      ],
    }
  }, [concepts, lineCumulative])

  const barData = {
    labels: langs.map((r) => r.language_name || r.language_code),
    datasets: [
      {
        label: 'Lemmas',
        data: langs.map((r) => r.count),
        backgroundColor: 'rgba(16, 185, 129, 0.65)',
      },
    ],
  }

  return (
    <div className="analytics learn-layout">
      <aside className="panel learn-filters-sidebar">
        <h2>Filters</h2>
        <p className="muted">
          Date range applies to Cards over time only. Lemmas by language is a current snapshot and
          does not use this range.
        </p>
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
            <p className="muted">
              New cards per day, or a running total.
            </p>
          </div>
          <button type="button" className="btn" onClick={() => void loadLine()}>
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
          <button type="button" className="btn" onClick={() => void loadBar()}>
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
