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

type ExercisesByHourResponse = {
  granularity: 'hour' | 'half_hour'
  slot_count: number
  buckets: { slot: number; success_count: number; hint_count: number; fail_count: number }[]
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

function slotLabel(slot: number, granularity: 'hour' | 'half_hour'): string {
  if (granularity === 'hour') {
    return `${slot}:00`
  }
  const h = Math.floor(slot / 2)
  const minute = (slot % 2) * 30
  return `${h}:${minute === 0 ? '00' : '30'}`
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
  }, [from, to])

  const loadHour = useCallback(async () => {
    setHourLoading(true)
    setHourErr(null)
    try {
      const q = new URLSearchParams({ from, to, granularity })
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
  }, [from, to, granularity, selectedTypes, selectedLangs])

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
          setExerciseTypes(
            [...new Set(types)].sort((a, b) =>
              formatExerciseTypeLabel(a).localeCompare(formatExerciseTypeLabel(b), undefined, {
                sensitivity: 'base',
              }),
            ),
          )
          const langRows = Array.isArray(d.languages) ? d.languages : []
          setLanguages(dedupeLanguages(langRows))
        }
      } catch {
        if (!cancelled) {
          setExerciseTypes([])
          setLanguages([])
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
              maxTicksLimit: granularity === 'half_hour' ? 24 : undefined,
            },
          },
          y: { stacked: true as const, beginAtZero: true, grid: { display: false } },
        },
      }
    }
    const b = hourData.buckets
    const g = hourData.granularity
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
            maxTicksLimit: granularity === 'half_hour' ? 24 : undefined,
            callback: (_tickVal: string | number, index: number) => {
              const row = b[index]
              return row ? slotLabel(row.slot, g) : ''
            },
          },
        },
        y: { stacked: true as const, beginAtZero: true, grid: { display: false } },
      },
    }
  }, [hourData, granularity])

  function toggleType(t: string) {
    setSelectedTypes((prev) => (prev.includes(t) ? prev.filter((x) => x !== t) : [...prev, t]))
  }

  function toggleLang(code: string) {
    setSelectedLangs((prev) => (prev.includes(code) ? prev.filter((x) => x !== code) : [...prev, code]))
  }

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
          <button type="button" className="btn" onClick={() => void loadLine()}>
            Refresh
          </button>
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
        <h2>Exercises by time of day</h2>
        <p className="muted">
          Counts by end time in each learner’s local clock (from their profile timezone; UTC if unset).
          Stacks show success, hint, and fail. Leave filter checkboxes empty to include all types and
          languages.
        </p>
        <div className="row">
          <label>
            Granularity{' '}
            <select
              value={granularity}
              onChange={(e) => setGranularity(e.target.value as 'hour' | 'half_hour')}
            >
              <option value="hour">Hour</option>
              <option value="half_hour">Half hour</option>
            </select>
          </label>
          <button type="button" className="btn" onClick={() => void loadHour()}>
            Refresh
          </button>
        </div>

        <div className="learn-filter-groups">
          <div className="learn-filter-group">
            <div className="learn-filter-heading">Exercise type</div>
            {dimLoading ? (
              <p className="muted learn-filter-hint">Loading types…</p>
            ) : exerciseTypes.length === 0 ? (
              <p className="muted learn-filter-hint">No types in range / data.</p>
            ) : (
              <div className="learn-filter-checkboxes">
                {exerciseTypes.map((t, i) => (
                  <label key={`ex-${i}-${t}`}>
                    <input
                      type="checkbox"
                      checked={selectedTypes.includes(t)}
                      onChange={() => toggleType(t)}
                    />
                    <span className="learn-filter-label-text">{formatExerciseTypeLabel(t)}</span>
                  </label>
                ))}
              </div>
            )}
          </div>
          <div className="learn-filter-group">
            <div className="learn-filter-heading">Target language</div>
            {dimLoading ? (
              <p className="muted learn-filter-hint">Loading languages…</p>
            ) : languages.length === 0 ? (
              <p className="muted learn-filter-hint">No languages in data.</p>
            ) : (
              <div className="learn-filter-checkboxes">
                {languages.map((lang, i) => (
                  <label key={`lang-${i}-${lang.language_code}`}>
                    <input
                      type="checkbox"
                      checked={selectedLangs.includes(lang.language_code)}
                      onChange={() => toggleLang(lang.language_code)}
                    />
                    <span className="learn-filter-label-text">
                      {lang.language_name} ({lang.language_code})
                    </span>
                  </label>
                ))}
              </div>
            )}
          </div>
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
  )
}
