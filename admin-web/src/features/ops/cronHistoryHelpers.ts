import type { AdminOpsCronRun } from '../../lib/contracts/adminOpsContract'

const FAILED_IN_SUMMARY = /\bfailed=(\d+)\b/

export const CRON_TICK_TIP_MARGIN = 8
export const CRON_TICK_TIP_GAP = 6
export const CRON_TICK_TIP_MAX_WIDTH_PX = 22 * 16

export type CronTickBox = {
  top: number
  right: number
  bottom: number
  left: number
  width: number
  height: number
}

export type CronTickViewport = {
  width: number
  height: number
  offsetLeft?: number
  offsetTop?: number
}

/** The job process itself failed. Item-level errors are partial, not failed. */
export function cronRunFailed(run: AdminOpsCronRun): boolean {
  if (run.finished_at == null) return false
  return run.exit_code != null && run.exit_code !== 0
}

/** The job completed but skipped some items (`failed=N` with N > 0). */
export function cronRunPartial(run: AdminOpsCronRun): boolean {
  if (run.finished_at == null) return false
  if (cronRunFailed(run)) return false
  const match = run.summary?.match(FAILED_IN_SUMMARY)
  return match != null && Number(match[1]) > 0
}

export function readVisualViewport(): CronTickViewport {
  const view = window.visualViewport
  if (view) {
    return {
      width: view.width,
      height: view.height,
      offsetLeft: view.offsetLeft,
      offsetTop: view.offsetTop,
    }
  }
  return { width: window.innerWidth, height: window.innerHeight }
}

export function placeCronTickTip(
  tick: CronTickBox,
  tip: { width: number; height: number },
  viewport: CronTickViewport,
  margin = CRON_TICK_TIP_MARGIN,
  gap = CRON_TICK_TIP_GAP,
): { top: number; left: number; maxWidth: number } {
  const originX = viewport.offsetLeft ?? 0
  const originY = viewport.offsetTop ?? 0
  const maxWidth = Math.max(1, Math.min(CRON_TICK_TIP_MAX_WIDTH_PX, viewport.width - margin * 2))
  const tipWidth = Math.min(tip.width, maxWidth)
  const minLeft = originX + margin
  const maxLeft = originX + viewport.width - tipWidth - margin
  const minTop = originY + margin
  const maxTop = originY + viewport.height - tip.height - margin

  const fitsAbove = tick.top - gap - tip.height >= minTop
  const fitsBelow = tick.bottom + gap + tip.height <= originY + viewport.height - margin
  let top = fitsAbove || !fitsBelow ? tick.top - gap - tip.height : tick.bottom + gap
  if (maxTop < minTop) {
    top = minTop
  } else {
    top = Math.min(Math.max(top, minTop), maxTop)
  }

  let left = tick.left + tick.width / 2 - tipWidth / 2
  if (maxLeft < minLeft) {
    left = minLeft
  } else {
    left = Math.min(Math.max(left, minLeft), maxLeft)
  }

  return { top, left, maxWidth }
}
