/**
 * Central palette for Chart.js in the admin app.
 * Order: pastel blue → pastel green → pastel gold.
 */
export const chartTheme = {
  /** Line / area charts: stroke + area fill */
  lineBlue: {
    borderColor: '#7eb3d9',
    backgroundColor: 'rgba(126, 179, 217, 0.22)',
  },
  /** Single-series vertical bar (e.g. lemmas by language) */
  barGreen: 'rgba(84, 178, 106, 0.88)',
  /** Stacked / multi-series bars: blue, green, gold (1st → 3rd) */
  stacked: {
    blue: 'rgba(91, 164, 216, 0.92)',
    green: 'rgba(133, 218, 170, 0.92)',
    gold: 'rgba(233, 176, 31, 0.95)',
  },
} as const

/** Ordered tuple for three stacked datasets (Success, Hint, Fail, etc.). */
export const chartStackedPastel = [
  chartTheme.stacked.blue,
  chartTheme.stacked.green,
  chartTheme.stacked.gold,
] as const
