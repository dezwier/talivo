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
import { Line } from 'react-chartjs-2'
import { apiFetch } from '../../lib/api'
import { MultiSelectDropdown } from '../../components/MultiSelectDropdown'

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

const LINE_CHART_DEFAULT_FROM = '2025-12-01'

type DailyBucket = { date: string; count: number }
type UsersOverTimeResponse = { buckets: DailyBucket[] }

type UserDimensionsResponse = {
  native_languages: { language_code: string; language_name: string }[]
  learning_languages: { language_code: string; language_name: string }[]
}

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

export function UserTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [lineLoading, setLineLoading] = useState(true)
  const [lineErr, setLineErr] = useState<string | null>(null)
  const [buckets, setBuckets] = useState<DailyBucket[]>([])
  const [cumulative, setCumulative] = useState(true)

  const [dimLoading, setDimLoading] = useState(true)
  const [nativeLangs, setNativeLangs] = useState<{ language_code: string; language_name: string }[]>(
    [],
  )
  const [learningLangs, setLearningLangs] = useState<
    { language_code: string; language_name: string }[]
  >([])
  const [selectedNative, setSelectedNative] = useState<string[]>([])
  const [selectedLearning, setSelectedLearning] = useState<string[]>([])

  const loadLine = useCallback(async () => {
    setLineLoading(true)
    setLineErr(null)
    try {
      const q = new URLSearchParams({ from, to })
      for (const c of selectedNative) {
        q.append('native_language', c)
      }
      for (const c of selectedLearning) {
        q.append('learning_language', c)
      }
      const data = await apiFetch<UsersOverTimeResponse>(
        `/api/v1/admin/analytics/users-over-time?${q.toString()}`,
      )
      setBuckets(fillBuckets(from, to, data.buckets))
    } catch (e) {
      setLineErr(e instanceof Error ? e.message : 'Failed to load')
      setBuckets([])
    } finally {
      setLineLoading(false)
    }
  }, [from, to, selectedNative, selectedLearning])

  useEffect(() => {
    void loadLine()
  }, [loadLine])

  useEffect(() => {
    let cancelled = false
    void (async () => {
      setDimLoading(true)
      try {
        const d = await apiFetch<UserDimensionsResponse>('/api/v1/admin/analytics/user-dimensions')
        if (!cancelled) {
          setNativeLangs(Array.isArray(d.native_languages) ? d.native_languages : [])
          setLearningLangs(Array.isArray(d.learning_languages) ? d.learning_languages : [])
        }
      } catch {
        if (!cancelled) {
          setNativeLangs([])
          setLearningLangs([])
          setSelectedNative([])
          setSelectedLearning([])
        }
      } finally {
        if (!cancelled) {
          setDimLoading(false)
        }
      }
    })()
    return () => {
      cancelled = true
    }
  }, [])

  const lineData = useMemo(() => {
    const labels = buckets.map((b) => b.date)
    const daily = buckets.map((b) => b.count)
    const data = cumulative ? cumulativeCounts(daily) : daily
    return {
      labels,
      datasets: [
        {
          label: cumulative ? 'Cumulative users' : 'New users per day',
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
          <MultiSelectDropdown
            title="Native language"
            loading={dimLoading}
            emptyText="No languages"
            allSummary="All native"
            options={nativeLangs.map((lang) => ({
              value: lang.language_code,
              label: `${lang.language_name} (${lang.language_code})`,
            }))}
            selected={selectedNative}
            onChange={setSelectedNative}
          />
          <MultiSelectDropdown
            title="Learning language"
            loading={dimLoading}
            emptyText="No languages"
            allSummary="All learning"
            options={learningLangs.map((lang) => ({
              value: lang.language_code,
              label: `${lang.language_name} (${lang.language_code})`,
            }))}
            selected={selectedLearning}
            onChange={setSelectedLearning}
          />
        </div>
      </aside>

      <div className="learn-charts-main">
        <section className="panel">
          <div className="chart-panel-header">
            <div className="chart-panel-header-text">
              <h2>Users over time</h2>
              <p className="muted">
                New user registrations per day (by account creation time), or a running total over the
                selected range.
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
                checked={cumulative}
                onChange={(e) => setCumulative(e.target.checked)}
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
      </div>
    </div>
  )
}
