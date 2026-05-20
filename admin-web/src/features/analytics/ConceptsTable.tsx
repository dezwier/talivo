import { useMemo, useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  deleteConcept,
  listConceptsAdmin,
  type ConceptAdminLemmaSummary,
  type ConceptAdminListItem,
  type ConceptSortColumn,
  type ConceptSortDir,
} from '../../lib/contracts/adminConceptContract'
import type { EntryKind } from '../../lib/contracts/adminAnalyticsContract'
import { MultiSelectDropdown } from '../../components/MultiSelectDropdown'

const SORT_COLUMNS: { key: ConceptSortColumn; label: string }[] = [
  { key: 'id', label: 'ID' },
  { key: 'user_id', label: 'User' },
  { key: 'updated_by_user_id', label: 'Updated by' },
  { key: 'term', label: 'Term' },
  { key: 'description', label: 'Description' },
  { key: 'cefr', label: 'CEFR' },
  { key: 'example_sentence', label: 'Example' },
  { key: 'word_type', label: 'Word type' },
  { key: 'attribution', label: 'Attribution' },
  { key: 'photo_created_at', label: 'Photo at' },
  { key: 'created_at', label: 'Created' },
  { key: 'updated_at', label: 'Updated' },
  { key: 'lemma_count', label: 'Lemmas' },
]

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed to load'
}

function formatDt(value: string | null): string {
  if (!value) return '—'
  return value.slice(0, 19).replace('T', ' ')
}

function cellText(value: string | number | null | undefined, maxLen = 80): string {
  if (value == null || value === '') return '—'
  const s = String(value)
  return s.length > maxLen ? `${s.slice(0, maxLen)}…` : s
}

type ConceptsTableProps = {
  from: string
  to: string
  entryKinds: EntryKind[]
  cefrLevels: string[]
  wordTypes: string[]
  languages: string[]
  userId: string
  termContains: string
  descriptionContains: string
  dimCefrLevels: string[]
  dimWordTypes: string[]
  dimLanguages: { language_code: string; language_name: string }[]
  dimLoading: boolean
  onCefrChange: (values: string[]) => void
  onWordTypesChange: (values: string[]) => void
  onLanguagesChange: (values: string[]) => void
  onUserIdChange: (value: string) => void
  onTermContainsChange: (value: string) => void
  onDescriptionContainsChange: (value: string) => void
}

function formatLemmaTooltip(lemmas: ConceptAdminLemmaSummary[]): string {
  if (lemmas.length === 0) {
    return 'No lemmas'
  }
  return lemmas
    .map((lemma) => {
      const label = `${lemma.language_code} (${lemma.language_name})`
      const text = lemma.text?.trim() ? lemma.text : '—'
      const kind = lemma.entry_kind ? ` [${lemma.entry_kind}]` : ''
      return `${label}: ${text}${kind}`
    })
    .join('\n')
}

function LemmasTooltipButton({ lemmas }: { lemmas: ConceptAdminLemmaSummary[] }) {
  const tooltip = formatLemmaTooltip(lemmas)
  return (
    <span className="lemma-tooltip-wrap">
      <button type="button" className="btn-sm">
        Lemmas
      </button>
      <span className="lemma-tooltip" role="tooltip">
        {tooltip.split('\n').map((line, i) => (
          <span key={i} className="lemma-tooltip-line">
            {line}
          </span>
        ))}
      </span>
    </span>
  )
}

export function ConceptsTable({
  from,
  to,
  entryKinds,
  cefrLevels,
  wordTypes,
  languages,
  userId,
  termContains,
  descriptionContains,
  dimCefrLevels,
  dimWordTypes,
  dimLanguages,
  dimLoading,
  onCefrChange,
  onWordTypesChange,
  onLanguagesChange,
  onUserIdChange,
  onTermContainsChange,
  onDescriptionContainsChange,
}: ConceptsTableProps) {
  const queryClient = useQueryClient()
  const [skip, setSkip] = useState(0)
  const limit = 50
  const [sortBy, setSortBy] = useState<ConceptSortColumn>('created_at')
  const [sortDir, setSortDir] = useState<ConceptSortDir>('desc')
  const [deleteErr, setDeleteErr] = useState<string | null>(null)
  const [deletingId, setDeletingId] = useState<number | null>(null)

  const entryKindsKey = useMemo(() => [...entryKinds].sort().join(','), [entryKinds])
  const cefrKey = useMemo(() => [...cefrLevels].sort().join(','), [cefrLevels])
  const wordTypesKey = useMemo(() => [...wordTypes].sort().join(','), [wordTypes])
  const langsKey = useMemo(() => [...languages].sort().join(','), [languages])
  const userIdTrim = userId.trim()
  const termTrim = termContains.trim()
  const descriptionTrim = descriptionContains.trim()

  const listQuery = useQuery({
    queryKey: adminQueryKeys.conceptList(
      from,
      to,
      skip,
      limit,
      entryKindsKey,
      cefrKey,
      wordTypesKey,
      langsKey,
      userIdTrim,
      termTrim,
      descriptionTrim,
      sortBy,
      sortDir,
    ),
    queryFn: () =>
      listConceptsAdmin({
        from,
        to,
        entryKinds,
        cefrLevels,
        wordTypes,
        languages,
        userId,
        termContains,
        descriptionContains,
        sortBy,
        sortDir,
        skip,
        limit,
      }),
  })

  const deleteMutation = useMutation({
    mutationFn: (conceptId: number) => deleteConcept(conceptId),
    onSuccess: async () => {
      setDeleteErr(null)
      await queryClient.invalidateQueries({ queryKey: ['admin', 'concepts'] })
      await queryClient.invalidateQueries({ queryKey: ['admin', 'analytics'] })
    },
    onError: (e: unknown) => {
      setDeleteErr(errMessage(e))
    },
    onSettled: () => {
      setDeletingId(null)
    },
  })

  const items = listQuery.data?.items ?? []
  const total = listQuery.data?.total ?? 0
  const loading = listQuery.isPending
  const listErr = listQuery.isError ? errMessage(listQuery.error) : null
  const displayErr = listErr ?? deleteErr

  function toggleSort(column: ConceptSortColumn) {
    setSkip(0)
    if (sortBy === column) {
      setSortDir((d) => (d === 'asc' ? 'desc' : 'asc'))
    } else {
      setSortBy(column)
      setSortDir(column === 'term' || column === 'id' ? 'asc' : 'desc')
    }
  }

  function sortIndicator(column: ConceptSortColumn): string {
    if (sortBy !== column) return ''
    return sortDir === 'asc' ? ' ▲' : ' ▼'
  }

  async function onDeleteRow(row: ConceptAdminListItem) {
    const ok = window.confirm(
      `Delete concept #${row.id} "${row.term}"?\n\nThis permanently removes the concept, its lemmas, and all user progress on those lemmas (same as Delete concept in the app).`,
    )
    if (!ok) return
    setDeleteErr(null)
    setDeletingId(row.id)
    deleteMutation.mutate(row.id)
  }

  return (
    <section className="panel concepts-table-panel">
      <div className="chart-panel-header">
        <div className="chart-panel-header-text">
          <h2>Concepts</h2>
          <p className="muted">
            All concept columns for cards created in the selected date range. Click a column header
            to sort.
          </p>
        </div>
        <button type="button" className="btn" onClick={() => void listQuery.refetch()}>
          Refresh
        </button>
      </div>

      <div className="concepts-table-filters">
        <label className="learn-filter-field">
          <span>Term</span>
          <input
            type="search"
            className="learn-filter-input"
            placeholder="Concept term…"
            value={termContains}
            onChange={(e) => {
              setSkip(0)
              onTermContainsChange(e.target.value)
            }}
          />
        </label>
        <label className="learn-filter-field">
          <span>Description</span>
          <input
            type="search"
            className="learn-filter-input"
            placeholder="Concept description…"
            value={descriptionContains}
            onChange={(e) => {
              setSkip(0)
              onDescriptionContainsChange(e.target.value)
            }}
          />
        </label>
        <label className="learn-filter-field">
          <span>User ID</span>
          <input
            type="text"
            inputMode="numeric"
            className="learn-filter-input"
            placeholder="Owner user_id"
            value={userId}
            onChange={(e) => {
              setSkip(0)
              onUserIdChange(e.target.value)
            }}
          />
        </label>
        <MultiSelectDropdown
          title="CEFR"
          loading={dimLoading}
          emptyText="No levels"
          allSummary="All CEFR"
          options={dimCefrLevels.map((level) => ({ value: level, label: level }))}
          selected={cefrLevels}
          onChange={(v) => {
            setSkip(0)
            onCefrChange(v)
          }}
        />
        <MultiSelectDropdown
          title="Word type"
          loading={dimLoading}
          emptyText="No types"
          allSummary="All types"
          options={dimWordTypes.map((wt) => ({ value: wt, label: wt }))}
          selected={wordTypes}
          onChange={(v) => {
            setSkip(0)
            onWordTypesChange(v)
          }}
        />
        <MultiSelectDropdown
          title="Lemma language"
          loading={dimLoading}
          emptyText="No languages"
          allSummary="All languages"
          options={dimLanguages.map((lang) => ({
            value: lang.language_code,
            label: `${lang.language_name} (${lang.language_code})`,
          }))}
          selected={languages}
          onChange={(v) => {
            setSkip(0)
            onLanguagesChange(v)
          }}
        />
      </div>

      {displayErr && <p className="error">{displayErr}</p>}
      {loading ? (
        <p className="muted">Loading…</p>
      ) : (
        <>
          <p className="muted">
            Showing {items.length} of {total}
          </p>
          <div className="table-wrap concepts-table-wrap">
            <table className="data-table concepts-data-table">
              <thead>
                <tr>
                  {SORT_COLUMNS.map((col) => (
                    <th key={col.key}>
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
                  <th aria-label="Actions" />
                </tr>
              </thead>
              <tbody>
                {items.map((row) => (
                  <tr key={row.id}>
                    <td>{row.id}</td>
                    <td>{row.user_id ?? '—'}</td>
                    <td>{row.updated_by_user_id ?? '—'}</td>
                    <td title={row.term}>{cellText(row.term, 48)}</td>
                    <td title={row.description ?? undefined}>{cellText(row.description)}</td>
                    <td>{row.cefr ?? '—'}</td>
                    <td title={row.example_sentence ?? undefined}>
                      {cellText(row.example_sentence)}
                    </td>
                    <td>{row.word_type ?? '—'}</td>
                    <td title={row.attribution ?? undefined}>{cellText(row.attribution, 40)}</td>
                    <td>{formatDt(row.photo_created_at)}</td>
                    <td>{formatDt(row.created_at)}</td>
                    <td>{formatDt(row.updated_at)}</td>
                    <td>{row.lemma_count}</td>
                    <td className="concepts-actions-cell">
                      <LemmasTooltipButton lemmas={row.lemmas ?? []} />
                      <button
                        type="button"
                        className="btn-sm btn-danger"
                        disabled={deletingId === row.id}
                        onClick={() => void onDeleteRow(row)}
                      >
                        {deletingId === row.id ? 'Deleting…' : 'Delete'}
                      </button>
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
  )
}
