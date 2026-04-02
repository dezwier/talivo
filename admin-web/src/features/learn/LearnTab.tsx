import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  Chart as ChartJS,
  CategoryScale,
  LinearScale,
  PointElement,
  LineElement,
  Title,
  Tooltip,
  Legend,
} from 'chart.js'
import { Line } from 'react-chartjs-2'
import { apiFetch } from '../../lib/api'

ChartJS.register(
  CategoryScale,
  LinearScale,
  PointElement,
  LineElement,
  Title,
  Tooltip,
  Legend,
)

const LINE_CHART_DEFAULT_FROM = '2025-12-01'

type DailyBucket = { date: string; count: number }
type ExercisesResponse = { buckets: DailyBucket[] }

function addDays(d: Date, n: number): Date {
  const x = new Date(d)
  x.setDate(x.getDate() + n)
  return x
}

function formatISODate(d: Date): string {
  return d.toISOString().slice(0, 10)
}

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

function cumulativeCounts(daily: number[]): number[] {
  let sum = 0
  return daily.map((c) => {
    sum += c
    return sum
  })
}

export function LearnTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [loading, setLoading] = useState(true)
  const [err, setErr] = useState<string | null>(null)
  const [buckets, setBuckets] = useState<DailyBucket[]>([])
  const [cumulative, setCumulative] = useState(true)

  const load = useCallback(async () => {
    setLoading(true)
    setErr(null)
    try {
      const q = new URLSearchParams({ from, to })
      const data = await apiFetch<ExercisesResponse>(
        `/api/v1/admin/analytics/exercises-over-time?${q.toString()}`,
      )
      setBuckets(fillBuckets(from, to, data.buckets))
    } catch (e) {
      setErr(e instanceof Error ? e.message : 'Failed to load')
      setBuckets([])
    } finally {
      setLoading(false)
    }
  }, [from, to])

  useEffect(() => {
    void load()
  }, [load])

  const lineData = useMemo(() => {
    const labels = buckets.map((b) => b.date)
    const daily = buckets.map((b) => b.count)
    const data = cumulative ? cumulativeCounts(daily) : daily
    return {
      labels,
      datasets: [
        {
          label: cumulative ? 'Cumulative exercises' : 'Exercises per day',
          data,
          borderColor: 'rgb(59, 130, 246)',
          backgroundColor: 'rgba(59, 130, 246, 0.15)',
          tension: 0.15,
          fill: true,
        },
      ],
    }
  }, [buckets, cumulative])

  return (
    <div className="analytics">
      <section className="panel">
        <h2>Exercises over time</h2>
        <p className="muted">
          Exercises completed per day (by end time), or a running total across the dates you pick —
          not lifetime totals.
        </p>
        <div className="row">
          <label>
            From{' '}
            <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} />
          </label>
          <label>
            To{' '}
            <input type="date" value={to} onChange={(e) => setTo(e.target.value)} />
          </label>
          <label>
            <input
              type="checkbox"
              checked={cumulative}
              onChange={(e) => setCumulative(e.target.checked)}
            />
            Cumulative
          </label>
          <button type="button" className="btn" onClick={() => void load()}>
            Refresh
          </button>
        </div>
        {err && <p className="error">{err}</p>}
        {loading ? (
          <p className="muted">Loading…</p>
        ) : err ? null : (
          <div className="chart-wrap">
            <Line
              data={lineData}
              options={{
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                  legend: { display: false },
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
