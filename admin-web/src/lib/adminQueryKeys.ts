/** Central query keys for admin API caches and invalidation. */

export const adminQueryKeys = {
  conceptsOverTime: (from: string, to: string) =>
    ['admin', 'analytics', 'concepts-over-time', from, to] as const,

  lemmasByLanguage: () => ['admin', 'analytics', 'lemmas-by-language'] as const,

  userDimensions: () => ['admin', 'analytics', 'user-dimensions'] as const,

  usersOverTime: (from: string, to: string, nativeSorted: string, learningSorted: string) =>
    ['admin', 'analytics', 'users-over-time', from, to, nativeSorted, learningSorted] as const,

  exerciseDimensions: () => ['admin', 'analytics', 'exercise-dimensions'] as const,

  exercisesOverTime: (from: string, to: string, typesSorted: string, langsSorted: string) =>
    ['admin', 'analytics', 'exercises-over-time', from, to, typesSorted, langsSorted] as const,

  exercisesByHour: (
    from: string,
    to: string,
    breakdown: string,
    granularity: string,
    typesSorted: string,
    langsSorted: string,
  ) =>
    [
      'admin',
      'analytics',
      'exercises-by-hour',
      from,
      to,
      breakdown,
      granularity,
      typesSorted,
      langsSorted,
    ] as const,

  languageFeatureLemmaDimensions: () =>
    ['admin', 'analytics', 'language-feature-lemma-dimensions'] as const,

  languageFeatureLemmaCounts: (
    langsSorted: string,
    primaryOnly: boolean,
    cefr: string,
    category: string,
  ) =>
    [
      'admin',
      'analytics',
      'language-feature-lemma-counts',
      langsSorted,
      String(primaryOnly),
      cefr,
      category,
    ] as const,

  languageFeatureReadStats: (
    from: string,
    to: string,
    lang: string,
    cefr: string,
    category: string,
  ) =>
    [
      'admin',
      'analytics',
      'language-feature-read-stats',
      from,
      to,
      lang,
      cefr,
      category,
    ] as const,

  reportDimensions: () => ['admin', 'content-reports', 'dimensions'] as const,

  reportOverTime: (
    from: string,
    to: string,
    statusSorted: string,
    reasonSorted: string,
    priorityMin: string,
    priorityMax: string,
    reportTargetTypeSorted: string,
  ) =>
    [
      'admin',
      'content-reports',
      'over-time',
      from,
      to,
      statusSorted,
      reasonSorted,
      priorityMin,
      priorityMax,
      reportTargetTypeSorted,
    ] as const,

  reportList: (
    from: string,
    to: string,
    skip: number,
    limit: number,
    statusSorted: string,
    reasonSorted: string,
    priorityMin: string,
    priorityMax: string,
    reportTargetTypeSorted: string,
  ) =>
    [
      'admin',
      'content-reports',
      'list',
      from,
      to,
      skip,
      limit,
      statusSorted,
      reasonSorted,
      priorityMin,
      priorityMax,
      reportTargetTypeSorted,
    ] as const,
}
