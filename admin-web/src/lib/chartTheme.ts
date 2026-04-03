/**
 * Central palette for Chart.js in the admin app.
 * Line charts: dark pastel green. Stacked bars: success / hint / fail (green, orange, red pastels).
 */
export const chartTheme = {
  /** Line / area charts: dark pastel green stroke + soft fill (all admin line charts use this). */
  line: {
    borderColor: '#4d7a62',
    backgroundColor: 'rgba(77, 122, 98, 0.24)',
  },
  /** Single-series vertical bar (e.g. lemmas by language) */
  barGreen: 'rgba(43, 126, 43, 0.92)',
  /** Stacked exercise outcomes: Success → Hint → Fail */
  stacked: {
    success: 'rgba(43, 126, 43, 0.92)',
    hint: 'rgba(245, 185, 130, 0.92)',
    fail: 'rgba(183, 53, 53, 0.92)',
  },
} as const

/** Ordered for Chart.js datasets: Success, Hint, Fail. */
export const chartStackedPastel = [
  chartTheme.stacked.success,
  chartTheme.stacked.hint,
  chartTheme.stacked.fail,
] as const
