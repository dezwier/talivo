import type { PlatformConfigItem } from '../../lib/contracts/adminPlatformConfigContract'

export const EXERCISE_FLOW_KEYS = ['new', 'learned', 'practice_swipe', 'drawer_single'] as const

function stringArrayValue(value: unknown): string[] {
  if (!Array.isArray(value)) return []
  return value.filter((code): code is string => typeof code === 'string')
}

export function buildEnabledLanguageCodesValue(
  enabledCodes: string[],
  allLanguageCodes: string[],
): string[] | null {
  const normalizedEnabled = [...new Set(enabledCodes)].sort()
  const normalizedAll = [...new Set(allLanguageCodes)].sort()
  const allSelected =
    normalizedAll.length > 0 &&
    normalizedEnabled.length === normalizedAll.length &&
    normalizedAll.every((code) => normalizedEnabled.includes(code))
  return allSelected ? null : normalizedEnabled
}

export function buildPlatformConfigUpdates(
  items: PlatformConfigItem[],
  draft: Record<string, string>,
  exerciseDraft: Record<string, string>,
  languagesDraft: string[] | undefined,
): Record<string, unknown> {
  const updates: Record<string, unknown> = {}

  for (const item of items) {
    if (item.key === 'exercise_flows' || item.key === 'enabled_language_codes') continue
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

  const exerciseItem = items.find((i) => i.key === 'exercise_flows')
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

  if (languagesDraft !== undefined) {
    const languageItem = items.find((i) => i.key === 'enabled_language_codes')
    updates.enabled_language_codes = buildEnabledLanguageCodesValue(
      languagesDraft,
      stringArrayValue(languageItem?.default),
    )
  }

  return updates
}
