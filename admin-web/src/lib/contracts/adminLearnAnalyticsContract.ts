import { apiFetch } from '../api'

type ListQuery = Record<string, string | string[] | undefined>

function buildQuery(params: ListQuery): string {
  const query = new URLSearchParams()
  for (const [key, value] of Object.entries(params)) {
    if (value == null || value === '') continue
    if (Array.isArray(value)) {
      for (const item of value) {
        if (item) query.append(key, item)
      }
      continue
    }
    query.append(key, value)
  }
  return query.toString()
}

export function getExerciseDimensions<T>(): Promise<T> {
  return apiFetch<T>('/api/v1/admin/analytics/exercise-dimensions')
}

export function getExercisesOverTime<T>(params: {
  from: string
  to: string
  exerciseTypes: string[]
  languages: string[]
}): Promise<T> {
  const query = buildQuery({
    from: params.from,
    to: params.to,
    exercise_type: params.exerciseTypes,
    language: params.languages,
  })
  return apiFetch<T>(`/api/v1/admin/analytics/exercises-over-time?${query}`)
}

export function getExercisesByHour<T>(params: {
  from: string
  to: string
  breakdown: string
  granularity?: 'hour' | 'half_hour'
  exerciseTypes: string[]
  languages: string[]
}): Promise<T> {
  const query = buildQuery({
    from: params.from,
    to: params.to,
    breakdown: params.breakdown,
    granularity: params.granularity,
    exercise_type: params.exerciseTypes,
    language: params.languages,
  })
  return apiFetch<T>(`/api/v1/admin/analytics/exercises-by-hour?${query}`)
}

export function getGrammarLemmaDimensions<T>(): Promise<T> {
  return apiFetch<T>('/api/v1/admin/analytics/grammar-lemma-dimensions')
}

export function getGrammarFeatureLemmaCounts<T>(params: {
  language: string
  isPrimary?: boolean
  cefr?: string
  category?: string
}): Promise<T> {
  const query = buildQuery({
    language: params.language,
    is_primary: params.isPrimary ? 'true' : undefined,
    cefr: params.cefr,
    category: params.category,
  })
  return apiFetch<T>(`/api/v1/admin/analytics/grammar-feature-lemma-counts?${query}`)
}

export function getGrammarFeatureReadStats<T>(params: {
  language: string
  cefr?: string
  category?: string
}): Promise<T> {
  const query = buildQuery({
    language: params.language,
    cefr: params.cefr,
    category: params.category,
  })
  return apiFetch<T>(`/api/v1/admin/analytics/grammar-feature-read-stats?${query}`)
}
