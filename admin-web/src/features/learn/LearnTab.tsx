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
import { Bar, Line } from 'react-chartjs-2'
import { apiFetch } from '../../lib/api'
import { MultiSelectDropdown } from '../../components/MultiSelectDropdown'
import { formatExerciseTypeLabel } from '../../lib/exerciseTypeLabels'
import { normalizeStringList } from '../../lib/normalizeApiLists'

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
type ExercisesResponse = { buckets: DailyBucket[] }

type ExerciseDimensionsResponse = {
  exercise_types: string[]
  languages: { language_code: string; language_name: string }[]
}

type Breakdown = 'time_of_day' | 'weekday' | 'day_of_month' | 'day_of_year'

type ExercisesByHourResponse = {
  breakdown: Breakdown
  granularity: 'hour' | 'half_hour' | null
  slot_count: number
  buckets: { slot: number; success_count: number; hint_count: number; fail_count: number }[]
}

const WEEKDAY_LABELS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'] as const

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

function slotLabel(slot: number, granularity: 'hour' | 'half_hour'): string {
  if (granularity === 'hour') {
    return `${slot}:00`
  }
  const h = Math.floor(slot / 2)
  const minute = (slot % 2) * 30
  return `${h}:${minute === 0 ? '00' : '30'}`
}

function bucketAxisLabel(
  breakdown: Breakdown,
  granularity: 'hour' | 'half_hour' | null,
  slot: number,
): string {
  if (breakdown === 'time_of_day') {
    return slotLabel(slot, granularity ?? 'hour')
  }
  if (breakdown === 'weekday') {
    return WEEKDAY_LABELS[slot] ?? ''
  }
  if (breakdown === 'day_of_month') {
    return String(slot + 1)
  }
  return String(slot + 1)
}

function dedupeLanguages(
  rows: { language_code: string; language_name: string }[],
): { language_code: string; language_name: string }[] {
  const seen = new Set<string>()
  const out: { language_code: string; language_name: string }[] = []
  for (const r of rows) {
    if (seen.has(r.language_code)) continue
    seen.add(r.language_code)
    out.push(r)
  }
  return out
}

export function LearnTab() {
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [lineLoading, setLineLoading] = useState(true)
  const [lineErr, setLineErr] = useState<string | null>(null)
  const [buckets, setBuckets] = useState<DailyBucket[]>([])
  const [cumulative, setCumulative] = useState(true)

  const [breakdown, setBreakdown] = useState<Breakdown>('time_of_day')
  const [granularity, setGranularity] = useState<'hour' | 'half_hour'>('hour')
  const [hourLoading, setHourLoading] = useState(true)
  const [hourErr, setHourErr] = useState<string | null>(null)
  const [hourData, setHourData] = useState<ExercisesByHourResponse | null>(null)

  const [dimLoading, setDimLoading] = useState(true)
  const [exerciseTypes, setExerciseTypes] = useState<string[]>([])
  const [languages, setLanguages] = useState<{ language_code: string; language_name: string }[]>([])
  const [selectedTypes, setSelectedTypes] = useState<string[]>([])
  const [selectedLangs, setSelectedLangs] = useState<string[]>([])

  const loadLine = useCallback(async () => {
    setLineLoading(true)
    setLineErr(null)
    try {
      const q = new URLSearchParams({ from, to })
      for (const t of selectedTypes) {
        q.append('exercise_type', t)
      }
      for (const l of selectedLangs) {
        q.append('language', l)
      }
      const data = await apiFetch<ExercisesResponse>(
        `/api/v1/admin/analytics/exercises-over-time?${q.toString()}`,
      )
      setBuckets(fillBuckets(from, to, data.buckets))
    } catch (e) {
      setLineErr(e instanceof Error ? e.message : 'Failed to load')
      setBuckets([])
    } finally {
      setLineLoading(false)
    }
  }, [from, to, selectedTypes, selectedLangs])

  const loadHour = useCallback(async () => {
    setHourLoading(true)
    setHourErr(null)
    try {
      const q = new URLSearchParams({ from, to, breakdown })
      if (breakdown === 'time_of_day') {
        q.set('granularity', granularity)
      }
      for (const t of selectedTypes) {
        q.append('exercise_type', t)
      }
      for (const l of selectedLangs) {
        q.append('language', l)
      }
      const data = await apiFetch<ExercisesByHourResponse>(
        `/api/v1/admin/analytics/exercises-by-hour?${q.toString()}`,
      )
      setHourData(data)
    } catch (e) {
      setHourErr(e instanceof Error ? e.message : 'Failed to load')
      setHourData(null)
    } finally {
      setHourLoading(false)
    }
  }, [from, to, breakdown, granularity, selectedTypes, selectedLangs])

  useEffect(() => {
    void loadLine()
  }, [loadLine])

  useEffect(() => {
    void loadHour()
  }, [loadHour])

  useEffect(() => {
    let cancelled = false
    void (async () => {
      setDimLoading(true)
      try {
        const d = await apiFetch<ExerciseDimensionsResponse>(
          '/api/v1/admin/analytics/exercise-dimensions',
        )
        if (!cancelled) {
          const types = normalizeStringList(d.exercise_types)
          const sortedTypes = [...new Set(types)].sort((a, b) =>
            formatExerciseTypeLabel(a).localeCompare(formatExerciseTypeLabel(b), undefined, {
              sensitivity: 'base',
            }),
          )
          setExerciseTypes(sortedTypes)

          const langRows = Array.isArray(d.languages) ? d.languages : []
          const langs = dedupeLanguages(langRows)
          setLanguages(langs)
        }
      } catch {
        if (!cancelled) {
          setExerciseTypes([])
          setLanguages([])
          setSelectedTypes([])
          setSelectedLangs([])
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

  const barData = useMemo(() => {
    if (!hourData) {
      return { labels: [] as string[], datasets: [] as { label: string; data: number[]; backgroundColor: string }[] }
    }
    const { buckets: b } = hourData
    // Stable unique category keys (Chart.js / react-chartjs-2 use labels as React keys).
    const labels = b.map((_, i) => `t${i}`)
    return {
      labels,
      datasets: [
        {
          label: 'Success',
          data: b.map((row) => row.success_count),
          backgroundColor: 'rgba(74, 112, 90, 0.92)',
        },
        {
          label: 'Hint',
          data: b.map((row) => row.hint_count),
          backgroundColor: 'rgba(168, 143, 92, 0.88)',
        },
        {
          label: 'Fail',
          data: b.map((row) => row.fail_count),
          backgroundColor: 'rgba(143, 92, 92, 0.92)',
        },
      ],
    }
  }, [hourData])

  const barOptions = useMemo(() => {
    if (!hourData) {
      return {
        responsive: true as const,
        maintainAspectRatio: false as const,
        plugins: { legend: { position: 'top' as const } },
        scales: {
          x: {
            stacked: true as const,
            grid: { display: false },
            ticks: {
              maxRotation: 45,
              minRotation: 0,
              autoSkip: true,
              maxTicksLimit: undefined as number | undefined,
            },
          },
          y: { stacked: true as const, beginAtZero: true, grid: { display: false } },
        },
      }
    }
    const b = hourData.buckets
    const bd = hourData.breakdown
    const g = hourData.granularity
    const maxTicks =
      bd === 'time_of_day'
        ? g === 'half_hour'
          ? 24
          : undefined
        : bd === 'day_of_year'
          ? 18
          : bd === 'day_of_month'
            ? 16
            : undefined
    const tickRotation = bd === 'day_of_year' ? 65 : 45
    return {
      responsive: true as const,
      maintainAspectRatio: false as const,
      plugins: { legend: { position: 'top' as const } },
      scales: {
        x: {
          stacked: true as const,
          grid: { display: false },
          ticks: {
            maxRotation: tickRotation,
            minRotation: 0,
            autoSkip: true,
            maxTicksLimit: maxTicks,
            callback: (_tickVal: string | number, index: number) => {
              const row = b[index]
              return row ? bucketAxisLabel(bd, g, row.slot) : ''
            },
          },
        },
        y: { stacked: true as const, beginAtZero: true, grid: { display: false } },
      },
    }
  }, [hourData])

  return (
    <div className="analytics learn-layout">
      <aside className="panel learn-filters-sidebar">
        <h2>Filters</h2>
        <p className="muted">
          Date range and optional exercise type / language filters apply to both charts. Leave a filter
          empty (no checkboxes) to include all types or languages.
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
          <MultiSelectDropdown
            title="Exercise types"
            loading={dimLoading}
            emptyText="No types"
            allSummary="All types"
            options={exerciseTypes.map((t) => ({
              value: t,
              label: formatExerciseTypeLabel(t),
            }))}
            selected={selectedTypes}
            onChange={setSelectedTypes}
          />
          <MultiSelectDropdown
            title="Target languages"
            loading={dimLoading}
            emptyText="No languages"
            allSummary="All languages"
            options={languages.map((lang) => ({
              value: lang.language_code,
              label: `${lang.language_name} (${lang.language_code})`,
            }))}
            selected={selectedLangs}
            onChange={setSelectedLangs}
          />
        </div>
      </aside>

      <div className="learn-charts-main">
      <section className="panel">
        <div className="chart-panel-header">
          <div className="chart-panel-header-text">
            <h2>Exercises over time</h2>
            <p className="muted">
              Exercises completed per day (by end time), or a running total.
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

      <section className="panel learn-hour-panel">
        <div className="chart-panel-header">
          <div className="chart-panel-header-text">
            <h2>Exercises by local pattern</h2>
            <p className="muted">
              Buckets use each learner’s profile timezone (UTC if unset). Choose time of day, weekday,
              calendar day, or day-of-year.
            </p>
          </div>
          <button type="button" className="btn" onClick={() => void loadHour()}>
            Refresh
          </button>
        </div>
        <div className="chart-panel-controls">
          <label className="learn-filter-select-label">
            <span className="learn-filter-select-title">Breakdown</span>
            <select
              value={breakdown}
              onChange={(e) => setBreakdown(e.target.value as Breakdown)}
            >
              <option value="time_of_day">Time of day</option>
              <option value="weekday">Weekday</option>
              <option value="day_of_month">Day of month</option>
              <option value="day_of_year">Day of year</option>
            </select>
          </label>
          {breakdown === 'time_of_day' ? (
            <label className="learn-filter-select-label">
              <span className="learn-filter-select-title">Granularity</span>
              <select
                value={granularity}
                onChange={(e) => setGranularity(e.target.value as 'hour' | 'half_hour')}
              >
                <option value="hour">Hour</option>
                <option value="half_hour">Half hour</option>
              </select>
            </label>
          ) : null}
        </div>

        <div className="chart-wrap chart-wrap-tall">
          {hourLoading ? (
            <div className="chart-loading">
              <p className="muted">Loading…</p>
            </div>
          ) : hourErr ? (
            <div className="chart-loading">
              <p className="error">{hourErr}</p>
            </div>
          ) : hourData ? (
            <Bar data={barData} options={barOptions} />
          ) : null}
        </div>
      </section>
      </div>
    </div>
  )
}
