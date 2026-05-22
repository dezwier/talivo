import { useMemo, useState } from 'react'
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { adminQueryKeys } from '../../lib/adminQueryKeys'
import {
  fetchPlatformConfig,
  patchPlatformConfig,
  type PlatformConfigGroup,
  type PlatformConfigItem,
} from '../../lib/contracts/adminPlatformConfigContract'

const GROUP_LABELS: Record<PlatformConfigGroup, string> = {
  quotas: 'Quotas',
  ai: 'AI (Gemini)',
  notifications: 'Notifications',
  exercise: 'Exercise flows',
}

const GROUP_ORDER: PlatformConfigGroup[] = ['quotas', 'ai', 'notifications', 'exercise']

const EXERCISE_FLOW_KEYS = ['new', 'learned', 'practice_swipe', 'drawer_single'] as const

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed'
}

function scalarToInput(item: PlatformConfigItem): string {
  const v = item.effective
  if (v === null || v === undefined) return ''
  return String(v)
}

function formatDefaultLabel(item: PlatformConfigItem): string {
  const d = item.default
  if (item.key === 'gemini_grammar_tag_model' && (d === '' || d === null || d === undefined)) {
    return '(empty — inherits Gemini model)'
  }
  return String(d)
}

function inUseValue(item: PlatformConfigItem): string {
  if (item.resolved_effective !== null && item.resolved_effective !== undefined) {
    return String(item.resolved_effective)
  }
  const e = item.effective
  if (e === '' || e === null || e === undefined) return '—'
  return String(e)
}

function inputPlaceholder(item: PlatformConfigItem): string | undefined {
  if (item.key === 'gemini_grammar_tag_model') {
    return 'Leave empty to use default Gemini model'
  }
  return undefined
}

function SourceBadge({ source }: { source: PlatformConfigItem['source'] }) {
  const isOverride = source === 'override'
  return (
    <span className={`config-badge ${isOverride ? 'config-badge--override' : 'config-badge--default'}`}>
      {isOverride ? 'DB override' : 'No DB override'}
    </span>
  )
}

export function ConfigTab() {
  const queryClient = useQueryClient()
  const { data, isLoading, error } = useQuery({
    queryKey: adminQueryKeys.platformConfig(),
    queryFn: fetchPlatformConfig,
  })

  const [draft, setDraft] = useState<Record<string, string>>({})
  const [exerciseDraft, setExerciseDraft] = useState<Record<string, string>>({})
  const [saveErr, setSaveErr] = useState<string | null>(null)
  const [saveOk, setSaveOk] = useState<string | null>(null)

  const items = data?.items ?? []
  const hasDraft = Object.keys(draft).length > 0 || Object.keys(exerciseDraft).length > 0

  const byGroup = useMemo(() => {
    const map = new Map<PlatformConfigGroup, PlatformConfigItem[]>()
    for (const item of items) {
      const list = map.get(item.group) ?? []
      list.push(item)
      map.set(item.group, list)
    }
    return map
  }, [items])

  const exerciseItem = items.find((i) => i.key === 'exercise_flows')

  const saveMutation = useMutation({
    mutationFn: (updates: Record<string, unknown>) => patchPlatformConfig(updates),
    onSuccess: () => {
      void queryClient.invalidateQueries({ queryKey: adminQueryKeys.platformConfig() })
      setDraft({})
      setExerciseDraft({})
      setSaveOk('Saved.')
      setSaveErr(null)
    },
    onError: (e: unknown) => {
      setSaveErr(errMessage(e))
      setSaveOk(null)
    },
  })

  function getDraftValue(item: PlatformConfigItem): string {
    if (item.key in draft) return draft[item.key]
    return scalarToInput(item)
  }

  function onScalarChange(key: string, value: string) {
    setDraft((d) => ({ ...d, [key]: value }))
    setSaveOk(null)
  }

  function getExerciseDraft(flow: string): string {
    if (flow in exerciseDraft) return exerciseDraft[flow]
    if (!exerciseItem || typeof exerciseItem.effective !== 'object') return '[]'
    const flows = exerciseItem.effective as Record<string, unknown>
    return JSON.stringify(flows[flow] ?? [], null, 2)
  }

  function onExerciseChange(flow: string, value: string) {
    setExerciseDraft((d) => ({ ...d, [flow]: value }))
    setSaveOk(null)
  }

  function buildUpdates(): Record<string, unknown> {
    const updates: Record<string, unknown> = {}

    for (const item of items) {
      if (item.key === 'exercise_flows') continue
      if (!(item.key in draft)) continue
      const raw = draft[item.key].trim()
      if (item.type === 'int') {
        updates[item.key] = parseInt(raw, 10)
      } else if (item.type === 'float') {
        updates[item.key] = parseFloat(raw)
      } else {
        updates[item.key] = raw
      }
    }

    if (exerciseItem && Object.keys(exerciseDraft).length > 0) {
      const base =
        typeof exerciseItem.effective === 'object' && exerciseItem.effective !== null
          ? { ...(exerciseItem.effective as Record<string, unknown>) }
          : {}
      for (const flow of EXERCISE_FLOW_KEYS) {
        if (!(flow in exerciseDraft)) continue
        base[flow] = JSON.parse(exerciseDraft[flow])
      }
      updates.exercise_flows = base
    }

    return updates
  }

  function onSave() {
    setSaveErr(null)
    setSaveOk(null)
    try {
      const updates = buildUpdates()
      if (Object.keys(updates).length === 0) {
        setSaveErr('No changes to save.')
        return
      }
      saveMutation.mutate(updates)
    } catch (e: unknown) {
      setSaveErr(e instanceof Error ? e.message : 'Invalid JSON in exercise flows')
    }
  }

  async function onResetKey(key: string) {
    setSaveErr(null)
    setSaveOk(null)
    try {
      await patchPlatformConfig({ [key]: null })
      void queryClient.invalidateQueries({ queryKey: adminQueryKeys.platformConfig() })
      setDraft((d) => {
        const next = { ...d }
        delete next[key]
        return next
      })
      if (key === 'exercise_flows') setExerciseDraft({})
      setSaveOk(`Reset ${key} to default.`)
    } catch (e: unknown) {
      setSaveErr(errMessage(e))
    }
  }

  if (isLoading) {
    return (
      <div className="config-tab">
        <p className="config-loading muted">Loading platform config…</p>
      </div>
    )
  }

  if (error) {
    return (
      <div className="config-tab">
        <div className="config-alert config-alert--error" role="alert">
          {errMessage(error)}
        </div>
      </div>
    )
  }

  return (
    <div className="config-tab">
      <header className="config-hero panel">
        <div className="config-hero-text">
          <h2>Platform config</h2>
          <p className="muted">
            Database overrides for product limits and AI settings. When unset, env and code
            defaults apply. Changes propagate to all API instances within about a minute.
          </p>
        </div>
        <div className="config-hero-actions">
          {hasDraft && <span className="config-unsaved">Unsaved changes</span>}
          <button
            type="button"
            className="btn primary"
            disabled={saveMutation.isPending || !hasDraft}
            onClick={onSave}
          >
            {saveMutation.isPending ? 'Saving…' : 'Save changes'}
          </button>
        </div>
      </header>

      {saveErr && (
        <div className="config-alert config-alert--error" role="alert">
          {saveErr}
        </div>
      )}
      {saveOk && (
        <div className="config-alert config-alert--success" role="status">
          {saveOk}
        </div>
      )}

      <div className="config-sections">
        {GROUP_ORDER.map((group) => {
          const groupItems = byGroup.get(group) ?? []
          if (groupItems.length === 0) return null

          return (
            <section key={group} className="config-section panel">
              <header className="config-section-head">
                <h3>{GROUP_LABELS[group]}</h3>
                <span className="config-section-count muted">
                  {groupItems.length} {groupItems.length === 1 ? 'setting' : 'settings'}
                </span>
              </header>

              <div className={`config-field-grid ${group === 'exercise' ? 'config-field-grid--wide' : ''}`}>
                {groupItems.map((item) => {
                  if (item.key === 'exercise_flows') {
                    return (
                      <article key={item.key} className="config-field-card config-field-card--wide">
                        <div className="config-field-card__head">
                          <div>
                            <h4 className="config-field-title">{item.label}</h4>
                            <code className="config-field-key">{item.key}</code>
                          </div>
                          <button
                            type="button"
                            className="btn ghost btn-sm config-reset-btn"
                            onClick={() => void onResetKey(item.key)}
                          >
                            Reset to default
                          </button>
                        </div>
                        <p className="muted config-field-desc">{item.description}</p>
                        <div className="config-field-meta">
                          <SourceBadge source={item.source} />
                          {item.updated_by_username && (
                            <span className="muted">
                              {item.updated_by_username}
                              {item.updated_at ? ` · ${item.updated_at}` : ''}
                            </span>
                          )}
                        </div>
                        <div className="config-flows">
                          {EXERCISE_FLOW_KEYS.map((flow) => (
                            <div key={flow} className="config-flow-block">
                              <label className="config-flow-label" htmlFor={`cfg-flow-${flow}`}>
                                <code>{flow}</code>
                              </label>
                              <textarea
                                id={`cfg-flow-${flow}`}
                                className="config-input config-input--code"
                                rows={7}
                                value={getExerciseDraft(flow)}
                                onChange={(e) => onExerciseChange(flow, e.target.value)}
                                spellCheck={false}
                              />
                            </div>
                          ))}
                        </div>
                      </article>
                    )
                  }

                  const changed = item.key in draft

                  return (
                    <article
                      key={item.key}
                      className={`config-field-card${changed ? ' config-field-card--dirty' : ''}`}
                    >
                      <div className="config-field-card__head">
                        <div>
                          <h4 className="config-field-title">{item.label}</h4>
                          <code className="config-field-key">{item.key}</code>
                        </div>
                        <button
                          type="button"
                          className="btn ghost btn-sm config-reset-btn"
                          onClick={() => void onResetKey(item.key)}
                        >
                          Reset
                        </button>
                      </div>
                      <p className="muted config-field-desc">{item.description}</p>
                      <input
                        id={`cfg-${item.key}`}
                        className="config-input"
                        type={
                          item.type === 'float' ? 'number' : item.type === 'int' ? 'number' : 'text'
                        }
                        step={item.type === 'float' ? '0.1' : '1'}
                        min={item.min_value ?? undefined}
                        max={item.max_value ?? undefined}
                        value={getDraftValue(item)}
                        placeholder={inputPlaceholder(item)}
                        onChange={(e) => onScalarChange(item.key, e.target.value)}
                      />
                      <footer className="config-field-card__foot">
                        <SourceBadge source={item.source} />
                        <span className="config-effective muted">
                          In use: <strong>{inUseValue(item)}</strong>
                        </span>
                        <span className="config-default muted">
                          Baseline: {formatDefaultLabel(item)}
                        </span>
                        {item.source === 'override' && item.updated_by_username && (
                          <span className="muted">· {item.updated_by_username}</span>
                        )}
                      </footer>
                    </article>
                  )
                })}
              </div>
            </section>
          )
        })}
      </div>
    </div>
  )
}
