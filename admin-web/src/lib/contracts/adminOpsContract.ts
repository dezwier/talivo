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

export async function fetchAdminOps(): Promise<AdminOpsResponse> {
  return apiFetch<AdminOpsResponse>('/api/v1/admin/ops')
}
