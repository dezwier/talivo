import type { PlatformConfigItem } from '../../lib/contracts/adminPlatformConfigContract'

export type CronJobConfigDraft = {
  enabled: boolean
  schedule: string
  paramsText: string
}

export type CronJobsDraft = Record<string, CronJobConfigDraft>

function asJobMap(value: unknown): Record<string, Record<string, unknown>> {
  if (value && typeof value === 'object' && !Array.isArray(value)) {
    return value as Record<string, Record<string, unknown>>
  }
  return {}
}

export function cronJobsFromItem(item: PlatformConfigItem): CronJobsDraft {
  const raw = asJobMap(item.effective)
  const out: CronJobsDraft = {}
  for (const [id, entry] of Object.entries(raw)) {
    const params = entry?.params && typeof entry.params === 'object' ? entry.params : {}
    out[id] = {
      enabled: Boolean(entry?.enabled),
      schedule: typeof entry?.schedule === 'string' ? entry.schedule : '',
      paramsText: JSON.stringify(params, null, 2),
    }
  }
  return out
}

export function cronDraftToPayload(draft: CronJobsDraft): Record<string, unknown> {
  const out: Record<string, unknown> = {}
  for (const [id, job] of Object.entries(draft)) {
    out[id] = {
      enabled: job.enabled,
      schedule: job.schedule.trim(),
      params: JSON.parse(job.paramsText || '{}'),
    }
  }
  return out
}
