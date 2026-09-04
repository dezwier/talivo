import { describe, expect, it } from 'vitest'
import type { AdminOpsCronRun } from '../../lib/contracts/adminOpsContract'
import {
  cronRunFailed,
  cronRunPartial,
  CRON_TICK_TIP_MARGIN,
  placeCronTickTip,
} from './cronHistoryHelpers'

function run(partial: Partial<AdminOpsCronRun>): AdminOpsCronRun {
  return {
    id: 'r1',
    started_at: '2026-09-01T02:01:08Z',
    finished_at: '2026-09-01T02:03:34Z',
    exit_code: 0,
    duration_s: 146,
    summary: null,
    ...partial,
  }
}

describe('cronRunFailed', () => {
  it('treats exit 0 as ok when summary has failed=0', () => {
    expect(cronRunFailed(run({ summary: 'generated=3, skipped=0, failed=0' }))).toBe(false)
  })

  it('does not treat skipped items as a failed run', () => {
    expect(
      cronRunFailed(run({ summary: 'Pairs: en-tl\ngenerated=0, skipped=0, failed=1' })),
    ).toBe(false)
  })

  it('treats a non-zero exit as failed', () => {
    expect(cronRunFailed(run({ exit_code: 1, summary: 'generated=0, failed=0' }))).toBe(true)
  })

  it('does not treat an unfinished run as failed', () => {
    expect(cronRunFailed(run({ finished_at: null, exit_code: null }))).toBe(false)
  })
})

describe('cronRunPartial', () => {
  it('flags a completed run that skipped some items', () => {
    expect(
      cronRunPartial(run({ summary: 'en-lt A2: 1 user, 1 read (20)\ngenerated=20, failed=4' })),
    ).toBe(true)
  })

  it('is not partial when nothing was skipped', () => {
    expect(cronRunPartial(run({ summary: 'generated=20, failed=0' }))).toBe(false)
  })

  it('is not partial when the run itself failed', () => {
    expect(cronRunPartial(run({ exit_code: 1, summary: 'generated=0, failed=2' }))).toBe(false)
  })

  it('does not treat an unfinished run as partial', () => {
    expect(
      cronRunPartial(run({ finished_at: null, exit_code: null, summary: 'failed=1' })),
    ).toBe(false)
  })
})

describe('placeCronTickTip', () => {
  const viewport = { width: 400, height: 300, offsetLeft: 0, offsetTop: 0 }
  const tip = { width: 200, height: 80 }

  it('keeps a left-edge tick tooltip inside the viewport', () => {
    const placed = placeCronTickTip(
      { top: 40, right: 18, bottom: 58, left: 8, width: 10, height: 18 },
      tip,
      viewport,
    )
    expect(placed.left).toBe(CRON_TICK_TIP_MARGIN)
    expect(placed.left + 200).toBeLessThanOrEqual(viewport.width - CRON_TICK_TIP_MARGIN)
    expect(placed.top).toBeGreaterThanOrEqual(CRON_TICK_TIP_MARGIN)
  })

  it('flips below when there is no room above', () => {
    const placed = placeCronTickTip(
      { top: 12, right: 210, bottom: 30, left: 200, width: 10, height: 18 },
      tip,
      viewport,
    )
    expect(placed.top).toBe(30 + 6)
  })

  it('clamps a right-edge tick tooltip inside the viewport', () => {
    const placed = placeCronTickTip(
      { top: 120, right: 398, bottom: 138, left: 388, width: 10, height: 18 },
      tip,
      viewport,
    )
    expect(placed.left).toBe(viewport.width - 200 - CRON_TICK_TIP_MARGIN)
    expect(placed.top + 80).toBeLessThanOrEqual(viewport.height - CRON_TICK_TIP_MARGIN)
  })
})
