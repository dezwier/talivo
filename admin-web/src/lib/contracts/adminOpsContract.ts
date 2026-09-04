import { apiFetch } from '../api'

export type AdminOpsHintSeverity = 'info' | 'warning' | 'error'

export type AdminOpsHint = {
  code: string
  severity: AdminOpsHintSeverity
  message: string
}

export type AdminOpsHotPathStats = {
  n: number
  p50_ms: number | null
  p95_ms: number | null
  max_ms: number | null
}

export type AdminOpsResponse = {
  captured_at: string
  queue_mode: 'redis' | 'in_process'
  queues: {
    user_waiting: number | null
    admin_cron_waiting: number | null
  }
  pool: {
    size: number | null
    checkedout: number | null
    overflow: number | null
    checkedin: number | null
    process_limit: number | null
  }
  postgres: {
    max_connections: number | null
    topology_budget: number
    process_limit: number | null
  }
  lemma_indexes: Record<string, boolean>
  traffic: {
    json_n: number
    assets_n: number
  }
  hot_paths: Record<string, AdminOpsHotPathStats>
  hints: AdminOpsHint[]
}

export type AdminOpsCronHistoryStatus = 'ok' | 'partial' | 'running' | 'failed' | 'never'

export type AdminOpsCronRun = {
  id: string
  started_at: string
  finished_at: string | null
  exit_code: number | null
  duration_s: number | null
  summary: string | null
}

export type AdminOpsCronHistoryJob = {
  id: string
  enabled: boolean
  schedule: string
  status: AdminOpsCronHistoryStatus
  last_started_at: string | null
  last_finished_at: string | null
  last_exit_code: number | null
  last_duration_s: number | null
  ok_n: number
  partial_n: number
  fail_n: number
  runs: AdminOpsCronRun[]
}

export type AdminOpsCronHistoryResponse = {
  captured_at: string
  since: string
  jobs: AdminOpsCronHistoryJob[]
}

export async function fetchAdminOps(): Promise<AdminOpsResponse> {
  return apiFetch<AdminOpsResponse>('/api/v1/admin/ops')
}

export async function fetchAdminOpsCronHistory(): Promise<AdminOpsCronHistoryResponse> {
  return apiFetch<AdminOpsCronHistoryResponse>('/api/v1/admin/ops/cron-history')
}
