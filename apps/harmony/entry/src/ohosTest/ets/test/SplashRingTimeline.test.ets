/**
 * SplashRingTimeline —— 启动页环标描绘动效纯函数契约测试。
 *
 * 覆盖：时间线进度映射（环 0→270°/550ms、圆点弹出、品名淡入、750ms 封顶）、
 * 最短展示门控（检查与动画取较晚者、context 为空兜底 700ms 不叠加）、
 * 减动效跳过（直接终帧且不强制等待）、Canvas 几何与 SVG 静态版对照。
 */
import { describe, it, expect } from '@ohos/hypium'
import {
  SplashFrame,
  SplashRingGeometry,
  SplashRingTimeline
} from '../../../main/ets/features/pencil/pages/SplashRingTimeline'

function closeTo(actual: number, expected: number): boolean {
  return Math.abs(actual - expected) < 0.001
}

export default function splashRingTimelineTest(): void {
  describe('SplashRingTimeline', () => {
    it('timeline_constants_cap_at_750ms', 0, () => {
      expect(SplashRingTimeline.TOTAL_MS).assertEqual(750)
      expect(SplashRingTimeline.RING_MS).assertEqual(550)
      expect(SplashRingTimeline.DOT_START_MS + SplashRingTimeline.DOT_MS <= 750).assertEqual(true)
      expect(SplashRingTimeline.NAME_START_MS + SplashRingTimeline.NAME_MS <= 750).assertEqual(true)
      expect(SplashRingTimeline.SUB_START_MS + SplashRingTimeline.SUB_MS).assertEqual(750)
    })

    it('frame_at_zero_is_blank', 0, () => {
      const frame: SplashFrame = SplashRingTimeline.frameAt(0, false)
      expect(frame.ringSweepDeg).assertEqual(0)
      expect(frame.dotScale).assertEqual(0)
      expect(frame.nameOpacity).assertEqual(0)
      expect(frame.subOpacity).assertEqual(0)
    })

    it('ring_sweeps_to_270deg_by_550ms_with_ease_out', 0, () => {
      const mid: SplashFrame = SplashRingTimeline.frameAt(275, false)
      // easeOutCubic(0.5) = 0.875 → 236.25°，快于线性一半
      expect(closeTo(mid.ringSweepDeg, 236.25)).assertEqual(true)
      const done: SplashFrame = SplashRingTimeline.frameAt(550, false)
      expect(done.ringSweepDeg).assertEqual(270)
    })

    it('dot_pops_with_overshoot_and_settles_at_650ms', 0, () => {
      expect(SplashRingTimeline.frameAt(459, false).dotScale).assertEqual(0)
      const popping: SplashFrame = SplashRingTimeline.frameAt(555, false)
      expect(popping.dotScale > 1).assertEqual(true)
      expect(closeTo(SplashRingTimeline.frameAt(650, false).dotScale, 1)).assertEqual(true)
    })

    it('brand_name_fades_in_and_reaches_full_opacity', 0, () => {
      expect(SplashRingTimeline.frameAt(300, false).nameOpacity).assertEqual(0)
      expect(SplashRingTimeline.frameAt(700, false).nameOpacity).assertEqual(1)
      expect(SplashRingTimeline.frameAt(380, false).subOpacity).assertEqual(0)
      const mid: SplashFrame = SplashRingTimeline.frameAt(500, false)
      expect(mid.nameOpacity > 0 && mid.nameOpacity < 1).assertEqual(true)
      expect(mid.subOpacity > 0 && mid.subOpacity < 1).assertEqual(true)
    })

    it('final_frame_holds_after_cap_without_looping', 0, () => {
      const atCap: SplashFrame = SplashRingTimeline.frameAt(750, false)
      const later: SplashFrame = SplashRingTimeline.frameAt(5000, false)
      expect(atCap.ringSweepDeg).assertEqual(270)
      expect(atCap.dotScale).assertEqual(1)
      expect(atCap.nameOpacity).assertEqual(1)
      expect(atCap.subOpacity).assertEqual(1)
      expect(later.ringSweepDeg).assertEqual(atCap.ringSweepDeg)
      expect(later.dotScale).assertEqual(atCap.dotScale)
      expect(later.nameOpacity).assertEqual(atCap.nameOpacity)
      expect(later.subOpacity).assertEqual(atCap.subOpacity)
    })

    it('negative_elapsed_clamps_to_start', 0, () => {
      const frame: SplashFrame = SplashRingTimeline.frameAt(-100, false)
      expect(frame.ringSweepDeg).assertEqual(0)
      expect(frame.nameOpacity).assertEqual(0)
    })

    it('min_display_gate_waits_for_later_of_check_and_animation', 0, () => {
      expect(SplashRingTimeline.shouldNavigate(false, 5000, false)).assertEqual(false)
      expect(SplashRingTimeline.shouldNavigate(true, 749, false)).assertEqual(false)
      expect(SplashRingTimeline.shouldNavigate(true, 750, false)).assertEqual(true)
      expect(SplashRingTimeline.shouldNavigate(true, 5000, false)).assertEqual(true)
      expect(SplashRingTimeline.remainingWaitMs(200, false)).assertEqual(550)
      expect(SplashRingTimeline.remainingWaitMs(900, false)).assertEqual(0)
    })

    it('fallback_wait_takes_later_of_700ms_and_min_display_without_stacking', 0, () => {
      expect(SplashRingTimeline.fallbackWaitMs(0, false)).assertEqual(750)
      expect(SplashRingTimeline.fallbackWaitMs(700, false)).assertEqual(50)
      expect(SplashRingTimeline.fallbackWaitMs(750, false)).assertEqual(0)
      expect(SplashRingTimeline.fallbackWaitMs(0, true)).assertEqual(700)
      expect(SplashRingTimeline.fallbackWaitMs(700, true)).assertEqual(0)
    })

    it('reduce_motion_jumps_to_final_frame_without_forced_wait', 0, () => {
      const frame: SplashFrame = SplashRingTimeline.frameAt(0, true)
      expect(frame.ringSweepDeg).assertEqual(270)
      expect(frame.dotScale).assertEqual(1)
      expect(frame.nameOpacity).assertEqual(1)
      expect(frame.subOpacity).assertEqual(1)
      expect(SplashRingTimeline.minDisplayMs(true)).assertEqual(0)
      expect(SplashRingTimeline.remainingWaitMs(0, true)).assertEqual(0)
      expect(SplashRingTimeline.shouldNavigate(true, 0, true)).assertEqual(true)
    })

    it('geometry_matches_static_svg_ring', 0, () => {
      // 环外径 = 2 * (弧半径 + 线宽 / 2) = 108，与静态版一致
      const outer: number = 2 * (SplashRingGeometry.ARC_RADIUS + SplashRingGeometry.STROKE_WIDTH / 2)
      expect(closeTo(outer, 108)).assertEqual(true)
      expect(closeTo(SplashRingGeometry.CANVAS_SIZE, 117.818)).assertEqual(true)
      expect(closeTo(SplashRingGeometry.CANVAS_OFFSET, 4.909)).assertEqual(true)
      expect(closeTo(SplashRingGeometry.CENTER, SplashRingGeometry.CANVAS_SIZE / 2)).assertEqual(true)
      // 圆点在弧顶，顶部高出环外缘（SVG 原样）但不超出画布
      const dotTop: number = SplashRingGeometry.DOT_CENTER_Y - SplashRingGeometry.DOT_RADIUS
      expect(dotTop > 0).assertEqual(true)
      expect(dotTop < SplashRingGeometry.CENTER - 54).assertEqual(true)
      expect(SplashRingGeometry.COLOR).assertEqual('#50ECA7')
    })
  })
}
