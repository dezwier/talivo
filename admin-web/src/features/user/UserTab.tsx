import { useMemo, useState } from 'react'
import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Line } from 'react-chartjs-2'
import { apiFetch } from '../../lib/api'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  deleteUserAdmin,
  listUsersAdmin,
  type UserAdminListItem,
  type UserSortColumn,
  type UserSortDir,
} from '../../lib/contracts/adminUserContract'
import {
  cumulativeCounts,
  fillBuckets,
  formatISODate,
  LINE_CHART_DEFAULT_FROM,
} from '../../lib/dateBuckets'
import { chartTheme } from '../../lib/chartTheme'
import { MultiSelectDropdown } from '../../components/MultiSelectDropdown'
import { FilterSidebar } from '../../components/FilterSidebar'
import { DeleteUserDialog } from './DeleteUserDialog'
import { EditUserDialog } from './EditUserDialog'

type DailyBucket = { date: string; count: number }
type UsersOverTimeResponse = { buckets: DailyBucket[] }

type UserDimensionsResponse = {
  native_languages: { language_code: string; language_name: string }[]
  learning_languages: { language_code: string; language_name: string }[]
}

const SORT_COLUMNS: { key: UserSortColumn; label: string }[] = [
  { key: 'id', label: 'ID' },
  { key: 'username', label: 'Username' },
  { key: 'email', label: 'Email' },
  { key: 'created_at', label: 'Created' },
  { key: 'lang_native', label: 'Native' },
  { key: 'lang_learning', label: 'Learning' },
  { key: 'is_admin', label: 'Admin' },
  { key: 'trophy_write_count', label: 'Trophy write' },
  { key: 'trophy_learn_count', label: 'Trophy learn' },
  { key: 'trophy_graduate_count', label: 'Trophy grad' },
]

const SORT_COLUMNS_BEFORE_NAME = SORT_COLUMNS.slice(0, 2)
const SORT_COLUMNS_BEFORE_SUBSCRIBER = SORT_COLUMNS.slice(2, 7)
const SORT_COLUMNS_AFTER_SUBSCRIBER = SORT_COLUMNS.slice(7)

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed to load'
}

function formatCreatedAt(iso: string): string {
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return iso
  return d.toLocaleString(undefined, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  })
}

function userColClass(
  key:
    | UserSortColumn
    | 'name'
    | 'subscriber'
    | 'daily_goal'
    | 'timezone'
    | 'actions',
): string {
  const classes = [`col-${key}`]
  if (key === 'id') classes.push('col-sticky')
  if (
    key === 'trophy_write_count' ||
    key === 'trophy_learn_count' ||
    key === 'trophy_graduate_count' ||
    key === 'daily_goal' ||
    key === 'timezone'
  ) {
    classes.push('col-hide-mobile')
  }
  return classes.join(' ')
}

function userFieldLabel(
  key:
    | UserSortColumn
    | 'name'
    | 'subscriber'
    | 'daily_goal'
    | 'timezone'
    | 'actions',
): string {
  const sortCol = SORT_COLUMNS.find((col) => col.key === key)
  if (sortCol) return sortCol.label
  const labels: Record<'name' | 'subscriber' | 'daily_goal' | 'timezone' | 'actions', string> = {
    name: 'Name',
    subscriber: 'Subscriber',
    daily_goal: 'Daily goal',
    timezone: 'Timezone',
    actions: 'Actions',
  }
  return labels[key as keyof typeof labels]
}

export function UserTab() {
  const queryClient = useQueryClient()
  const defaultTo = useMemo(() => formatISODate(new Date()), [])
  const [from, setFrom] = useState(LINE_CHART_DEFAULT_FROM)
  const [to, setTo] = useState(defaultTo)
  const [cumulative, setCumulative] = useState(true)

  const [selectedNative, setSelectedNative] = useState<string[]>([])
  const [selectedLearning, setSelectedLearning] = useState<string[]>([])
  const [search, setSearch] = useState('')

  const [skip, setSkip] = useState(0)
  const limit = 25
  const [sortBy, setSortBy] = useState<UserSortColumn>('created_at')
  const [sortDir, setSortDir] = useState<UserSortDir>('desc')

  const [deleteTarget, setDeleteTarget] = useState<UserAdminListItem | null>(null)
  const [deleteErr, setDeleteErr] = useState<string | null>(null)
  const [editTarget, setEditTarget] = useState<UserAdminListItem | null>(null)

  const nativeKey = useMemo(() => [...selectedNative].sort().join(','), [selectedNative])
  const learningKey = useMemo(() => [...selectedLearning].sort().join(','), [selectedLearning])
  const searchTrimmed = search.trim()

  const dimQuery = useQuery({
    queryKey: adminQueryKeys.userDimensions(),
    queryFn: () => apiFetch<UserDimensionsResponse>('/api/v1/admin/analytics/user-dimensions'),
  })

  const lineQuery = useQuery({
    queryKey: adminQueryKeys.usersOverTime(from, to, nativeKey, learningKey),
    queryFn: async () => {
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
      return fillBuckets(from, to, data.buckets)
    },
  })

  const listQuery = useQuery({
    queryKey: adminQueryKeys.userList(
      from,
      to,
      skip,
      limit,
      nativeKey,
      learningKey,
      searchTrimmed,
      sortBy,
      sortDir,
    ),
    queryFn: () =>
      listUsersAdmin({
        from,
        to,
        nativeLanguages: selectedNative,
        learningLanguages: selectedLearning,
        search: searchTrimmed,
        sortBy,
        sortDir,
        skip,
        limit,
      }),
    placeholderData: keepPreviousData,
  })

  const deleteMutation = useMutation({
    mutationFn: (userId: number) => deleteUserAdmin(userId),
    onSuccess: async () => {
      setDeleteErr(null)
      setDeleteTarget(null)
      await queryClient.invalidateQueries({ queryKey: ['admin', 'users'] })
      await queryClient.invalidateQueries({ queryKey: ['admin', 'analytics'] })
    },
    onError: (e: unknown) => {
      setDeleteErr(errMessage(e))
    },
  })

  const nativeLangs = dimQuery.data?.native_languages ?? []
  const learningLangs = dimQuery.data?.learning_languages ?? []
  const languageOptions = useMemo(() => {
    const byCode = new Map<string, { language_code: string; language_name: string }>()
    for (const lang of [...nativeLangs, ...learningLangs]) {
      byCode.set(lang.language_code, lang)
    }
    for (const row of listQuery.data?.items ?? []) {
      if (row.lang_native && !byCode.has(row.lang_native)) {
        byCode.set(row.lang_native, {
          language_code: row.lang_native,
          language_name: row.lang_native.toUpperCase(),
        })
      }
      if (row.lang_learning && !byCode.has(row.lang_learning)) {
        byCode.set(row.lang_learning, {
          language_code: row.lang_learning,
          language_name: row.lang_learning.toUpperCase(),
        })
      }
    }
    return [...byCode.values()]
  }, [nativeLangs, learningLangs, listQuery.data?.items])
  const dimLoading = dimQuery.isPending

  const lineLoading = lineQuery.isPending
  const lineErr = lineQuery.isError ? errMessage(lineQuery.error) : null

  const items = listQuery.data?.items ?? []
  const total = listQuery.data?.total ?? 0
  const tableLoading = listQuery.isPending && items.length === 0
  const tableErr = listQuery.isError ? errMessage(listQuery.error) : null
  const displayErr = tableErr ?? deleteErr

  const lineData = useMemo(() => {
    const buckets = lineQuery.data ?? []
    const labels = buckets.map((b) => b.date)
    const daily = buckets.map((b) => b.count)
    const data = cumulative ? cumulativeCounts(daily) : daily
    return {
      labels,
      datasets: [
        {
          label: cumulative ? 'Cumulative users' : 'New users per day',
          data,
          borderColor: chartTheme.line.borderColor,
          backgroundColor: chartTheme.line.backgroundColor,
          tension: 0.15,
          fill: true,
        },
      ],
    }
  }, [lineQuery.data, cumulative])

  function toggleSort(column: UserSortColumn) {
    setSkip(0)
    if (sortBy === column) {
      setSortDir((d) => (d === 'asc' ? 'desc' : 'asc'))
    } else {
      setSortBy(column)
      setSortDir(column === 'username' || column === 'id' ? 'asc' : 'desc')
    }
  }

  function sortIndicator(column: UserSortColumn): string {
    if (sortBy !== column) return ''
    return sortDir === 'asc' ? ' ▲' : ' ▼'
  }

  return (
    <div className="analytics learn-layout">
      <FilterSidebar>
        <div className="learn-filters-stack">
          <div className="learn-filter-field">
            <span>From</span>
            <input
              type="date"
              value={from}
              onChange={(e) => {
                setSkip(0)
                setFrom(e.target.value)
              }}
            />
          </div>
          <div className="learn-filter-field">
            <span>To</span>
            <input
              type="date"
              value={to}
              onChange={(e) => {
                setSkip(0)
                setTo(e.target.value)
              }}
            />
          </div>
          <label className="learn-filter-field">
            <span>Search</span>
            <input
              type="search"
              className="learn-filter-input"
              placeholder="Username, email, name…"
              value={search}
              onChange={(e) => {
                setSkip(0)
                setSearch(e.target.value)
              }}
            />
          </label>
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
            onChange={(next) => {
              setSkip(0)
              setSelectedNative(next)
            }}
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
            onChange={(next) => {
              setSkip(0)
              setSelectedLearning(next)
            }}
          />
        </div>
      </FilterSidebar>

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
            <button type="button" className="btn" onClick={() => void lineQuery.refetch()}>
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

        <section className="panel">
          <div className="chart-panel-header">
            <div className="chart-panel-header-text">
              <h2>Users</h2>
              <p className="muted">
                Accounts created in the selected date range. Delete uses the same permanent removal as
                account delete in the app.
              </p>
            </div>
            <button type="button" className="btn" onClick={() => void listQuery.refetch()}>
              Refresh
            </button>
          </div>
          {displayErr && <p className="error">{displayErr}</p>}
          {tableLoading ? (
            <p className="muted">Loading…</p>
          ) : (
            <>
              <p className="muted">
                Showing {items.length} of {total}
              </p>
              <div className="table-wrap table-wrap-users">
                <table className="data-table data-table-users">
                  <thead>
                    <tr>
                      {SORT_COLUMNS_BEFORE_NAME.map((col) => (
                        <th key={col.key} className={userColClass(col.key)}>
                          <button
                            type="button"
                            className="th-sort-btn"
                            onClick={() => toggleSort(col.key)}
                          >
                            {col.label}
                            {sortIndicator(col.key)}
                          </button>
                        </th>
                      ))}
                      <th className={userColClass('name')}>Name</th>
                      {SORT_COLUMNS_BEFORE_SUBSCRIBER.map((col) => (
                        <th key={col.key} className={userColClass(col.key)}>
                          <button
                            type="button"
                            className="th-sort-btn"
                            onClick={() => toggleSort(col.key)}
                          >
                            {col.label}
                            {sortIndicator(col.key)}
                          </button>
                        </th>
                      ))}
                      <th className={userColClass('subscriber')}>Subscriber</th>
                      {SORT_COLUMNS_AFTER_SUBSCRIBER.map((col) => (
                        <th key={col.key} className={userColClass(col.key)}>
                          <button
                            type="button"
                            className="th-sort-btn"
                            onClick={() => toggleSort(col.key)}
                          >
                            {col.label}
                            {sortIndicator(col.key)}
                          </button>
                        </th>
                      ))}
                      <th className={userColClass('daily_goal')}>Daily goal</th>
                      <th className={userColClass('timezone')}>Timezone</th>
                      <th className={userColClass('actions')} aria-label="Actions" />
                    </tr>
                  </thead>
                  <tbody>
                    {items.map((row) => (
                      <tr key={row.id}>
                        <td className={userColClass('id')} data-label={userFieldLabel('id')}>
                          {row.id}
                        </td>
                        <td
                          className={userColClass('username')}
                          data-label={userFieldLabel('username')}
                        >
                          {row.username}
                        </td>
                        <td className={userColClass('name')} data-label={userFieldLabel('name')}>
                          {row.full_name ?? '—'}
                        </td>
                        <td className={userColClass('email')} data-label={userFieldLabel('email')}>
                          {row.email}
                        </td>
                        <td
                          className={userColClass('created_at')}
                          data-label={userFieldLabel('created_at')}
                        >
                          {formatCreatedAt(row.created_at)}
                        </td>
                        <td
                          className={userColClass('lang_native')}
                          data-label={userFieldLabel('lang_native')}
                        >
                          {row.lang_native}
                        </td>
                        <td
                          className={userColClass('lang_learning')}
                          data-label={userFieldLabel('lang_learning')}
                        >
                          {row.lang_learning || '—'}
                        </td>
                        <td
                          className={userColClass('is_admin')}
                          data-label={userFieldLabel('is_admin')}
                        >
                          {row.is_admin ? 'Yes' : '—'}
                        </td>
                        <td
                          className={userColClass('subscriber')}
                          data-label={userFieldLabel('subscriber')}
                        >
                          {row.is_subscriber ? 'Yes' : '—'}
                        </td>
                        <td
                          className={userColClass('trophy_write_count')}
                          data-label={userFieldLabel('trophy_write_count')}
                        >
                          {row.trophy_write_count}
                        </td>
                        <td
                          className={userColClass('trophy_learn_count')}
                          data-label={userFieldLabel('trophy_learn_count')}
                        >
                          {row.trophy_learn_count}
                        </td>
                        <td
                          className={userColClass('trophy_graduate_count')}
                          data-label={userFieldLabel('trophy_graduate_count')}
                        >
                          {row.trophy_graduate_count}
                        </td>
                        <td
                          className={userColClass('daily_goal')}
                          data-label={userFieldLabel('daily_goal')}
                        >
                          {row.daily_goal}
                        </td>
                        <td
                          className={userColClass('timezone')}
                          data-label={userFieldLabel('timezone')}
                        >
                          {row.timezone ?? '—'}
                        </td>
                        <td
                          className={userColClass('actions')}
                          data-label={userFieldLabel('actions')}
                        >
                          <div className="concepts-actions-cell">
                            <button
                              type="button"
                              className="btn-sm"
                              disabled={deleteMutation.isPending}
                              onClick={() => setEditTarget(row)}
                            >
                              Edit
                            </button>
                            <button
                              type="button"
                              className="btn-sm btn-danger"
                              disabled={deleteMutation.isPending}
                              onClick={() => {
                                setDeleteErr(null)
                                setDeleteTarget(row)
                              }}
                            >
                              Delete
                            </button>
                          </div>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              <div className="pager">
                <button
                  type="button"
                  className="btn"
                  disabled={skip === 0}
                  onClick={() => setSkip(Math.max(0, skip - limit))}
                >
                  Previous
                </button>
                <button
                  type="button"
                  className="btn"
                  disabled={skip + limit >= total}
                  onClick={() => setSkip(skip + limit)}
                >
                  Next
                </button>
              </div>
            </>
          )}
        </section>
      </div>

      <EditUserDialog
        user={editTarget}
        languageOptions={languageOptions}
        onCancel={() => setEditTarget(null)}
        onSaved={async () => {
          setEditTarget(null)
          await queryClient.invalidateQueries({ queryKey: ['admin', 'users'] })
          await queryClient.invalidateQueries({ queryKey: ['admin', 'analytics'] })
        }}
      />

      <DeleteUserDialog
        user={deleteTarget}
        deleting={deleteMutation.isPending}
        error={deleteErr}
        onCancel={() => {
          if (!deleteMutation.isPending) {
            setDeleteTarget(null)
            setDeleteErr(null)
          }
        }}
        onConfirm={() => {
          if (deleteTarget) {
            deleteMutation.mutate(deleteTarget.id)
          }
        }}
      />
    </div>
  )
}
