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

const EXERCISE_FLOW_KEYS = ['new', 'learned', 'practice_swipe', 'drawer_single'] as const

function errMessage(e: unknown): string {
  return e instanceof Error ? e.message : 'Failed'
}

function scalarToInput(item: PlatformConfigItem): string {
  const v = item.effective
  if (v === null || v === undefined) return ''
  return String(v)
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

  function initExerciseDrafts() {
    if (!exerciseItem || typeof exerciseItem.effective !== 'object') return
    const flows = exerciseItem.effective as Record<string, unknown>
    const next: Record<string, string> = {}
    for (const flow of EXERCISE_FLOW_KEYS) {
      next[flow] = JSON.stringify(flows[flow] ?? [], null, 2)
    }
    setExerciseDraft(next)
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
    } else if (exerciseItem && EXERCISE_FLOW_KEYS.some((f) => f in exerciseDraft)) {
      const base =
        typeof exerciseItem.effective === 'object' && exerciseItem.effective !== null
          ? { ...(exerciseItem.effective as Record<string, unknown>) }
          : {}
      for (const flow of EXERCISE_FLOW_KEYS) {
        if (flow in exerciseDraft) {
          base[flow] = JSON.parse(exerciseDraft[flow])
        }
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

  if (isLoading) return <p className="muted">Loading platform config…</p>
  if (error) return <p className="error">{errMessage(error)}</p>

  return (
    <div className="config-tab">
      <header className="config-tab-header">
        <div>
          <h2>Platform config</h2>
          <p className="muted">
            Overrides stored in the database. Empty table uses env/code defaults. Changes apply
            within about a minute on all API instances (or immediately after save on this instance).
          </p>
        </div>
        <div className="config-tab-actions">
          <button
            type="button"
            className="btn primary"
            disabled={saveMutation.isPending}
            onClick={onSave}
          >
            {saveMutation.isPending ? 'Saving…' : 'Save changes'}
          </button>
        </div>
      </header>

      {saveErr && <p className="error">{saveErr}</p>}
      {saveOk && <p className="config-save-ok">{saveOk}</p>}

      {(['quotas', 'ai', 'notifications', 'exercise'] as const).map((group) => {
        const groupItems = byGroup.get(group) ?? []
        if (groupItems.length === 0) return null

        return (
          <section key={group} className="config-section">
            <h3>{GROUP_LABELS[group]}</h3>
            <div className="config-fields">
              {groupItems.map((item) => {
                if (item.key === 'exercise_flows') {
                  return (
                    <div key={item.key} className="config-field config-field--wide">
                      <div className="config-field-head">
                        <label>{item.label}</label>
                        <button
                          type="button"
                          className="btn ghost config-reset-btn"
                          onClick={() => void onResetKey(item.key)}
                        >
                          Reset to default
                        </button>
                      </div>
                      <p className="muted config-field-desc">{item.description}</p>
                      <p className="config-source">
                        Source: <strong>{item.source}</strong>
                        {item.updated_by_username && (
                          <>
                            {' '}
                            · {item.updated_by_username} · {item.updated_at}
                          </>
                        )}
                      </p>
                      {Object.keys(exerciseDraft).length === 0 && (
                        <button
                          type="button"
                          className="btn ghost"
                          onClick={initExerciseDrafts}
                        >
                          Edit exercise flows
                        </button>
                      )}
                      {EXERCISE_FLOW_KEYS.map((flow) => (
                        <label key={flow} className="config-exercise-flow">
                          Flow: <code>{flow}</code>
                          <textarea
                            rows={8}
                            value={getExerciseDraft(flow)}
                            onChange={(e) => onExerciseChange(flow, e.target.value)}
                            spellCheck={false}
                            disabled={Object.keys(exerciseDraft).length === 0}
                          />
                        </label>
                      ))}
                    </div>
                  )
                }

                return (
                  <div key={item.key} className="config-field">
                    <div className="config-field-head">
                      <label htmlFor={`cfg-${item.key}`}>{item.label}</label>
                      <button
                        type="button"
                        className="btn ghost config-reset-btn"
                        onClick={() => void onResetKey(item.key)}
                      >
                        Reset
                      </button>
                    </div>
                    <p className="muted config-field-desc">{item.description}</p>
                    <input
                      id={`cfg-${item.key}`}
                      type={item.type === 'float' ? 'number' : item.type === 'int' ? 'number' : 'text'}
                      step={item.type === 'float' ? '0.1' : '1'}
                      min={item.min_value ?? undefined}
                      max={item.max_value ?? undefined}
                      value={getDraftValue(item)}
                      onChange={(e) => onScalarChange(item.key, e.target.value)}
                    />
                    <p className="config-meta">
                      Effective: <strong>{String(item.effective)}</strong> ({item.source})
                      {item.source === 'override' && item.updated_by_username && (
                        <> · {item.updated_by_username}</>
                      )}
                      {' · '}
                      Default: {String(item.default)}
                    </p>
                  </div>
                )
              })}
            </div>
          </section>
        )
      })}
    </div>
  )
}
