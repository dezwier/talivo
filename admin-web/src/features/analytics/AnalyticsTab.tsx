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

export function AnalyticsTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const defaultFrom = useMemo(
    () => formatISODate(addDays(new Date(), -89)),
    [],
  )
  const [from, setFrom] = useState(defaultFrom)
  const [to, setTo] = useState(defaultTo)
  const [lineLoading, setLineLoading] = useState(true)
  const [barLoading, setBarLoading] = useState(true)
  const [lineErr, setLineErr] = useState<string | null>(null)
  const [barErr, setBarErr] = useState<string | null>(null)
  const [concepts, setConcepts] = useState<DailyBucket[]>([])
  const [langs, setLangs] = useState<LangRow[]>([])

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

  const lineData = {
    labels: concepts.map((b) => b.date),
    datasets: [
      {
        label: 'Cards',
        data: concepts.map((b) => b.count),
        borderColor: 'rgb(59, 130, 246)',
        backgroundColor: 'rgba(59, 130, 246, 0.15)',
        tension: 0.15,
        fill: true,
      },
    ],
  }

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
    <div className="analytics">
      <section className="panel">
        <h2>Cards over time</h2>
        <p className="muted">Daily new concepts (shown as Cards).</p>
        <div className="row">
          <label>
            From{' '}
            <input
              type="date"
              value={from}
              onChange={(e) => setFrom(e.target.value)}
            />
          </label>
          <label>
            To{' '}
            <input type="date" value={to} onChange={(e) => setTo(e.target.value)} />
          </label>
          <button type="button" className="btn" onClick={() => void loadLine()}>
            Refresh
          </button>
        </div>
        {lineErr && <p className="error">{lineErr}</p>}
        {lineLoading ? (
          <p className="muted">Loading…</p>
        ) : lineErr ? null : (
          <div className="chart-wrap">
            <Line
              data={lineData}
              options={{
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                  legend: { display: true },
                  title: { display: true, text: 'Cards per day' },
                },
                scales: { y: { beginAtZero: true } },
              }}
            />
          </div>
        )}
      </section>

      <section className="panel">
        <h2>Lemmas by language</h2>
        <p className="muted">Lemma counts per language (highest first).</p>
        {barErr && <p className="error">{barErr}</p>}
        {barLoading ? (
          <p className="muted">Loading…</p>
        ) : barErr ? null : (
          <div className="chart-wrap">
            <Bar
              data={barData}
              options={{
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                  legend: { display: false },
                  title: { display: true, text: 'Lemmas per language' },
                },
                scales: { y: { beginAtZero: true } },
              }}
            />
          </div>
        )}
      </section>
    </div>
  )
}
