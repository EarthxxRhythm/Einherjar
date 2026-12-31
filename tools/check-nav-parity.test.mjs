#!/usr/bin/env node
/**
 * check-nav-parity.test.mjs —— 底部导航 F1 的双端几何/弹簧对等断言。
 *
 * 为什么要有它：底栏是**同一个设计规格两端实现**（鸿蒙 `NavBarGeometry.ets` /
 * 安卓 `FtNavGeometry.kt`）。这类常量最容易出的缺陷不是「写错」，而是「改一端忘另一端」——
 * 单元测试各自绿、真机并排一比就发现轨道宽了 16vp。
 *
 * 判据（全部读源码字面量，不执行任何一端）：
 *   1. 两端几何常量**同名同值**；
 *   2. 轨道宽 = 4 格 + 两侧内边距（推导，不是第二个手写数）；
 *   3. 按压态余量：滑块 48 × lift 1.06 = 50.88 仍低于轨道 60（上下各留 4.56vp）；
 *   4. 弹簧：鸿蒙的 `springMotion(T, ζ)` 与安卓的 `spring(ζ, k)` 满足 k = 4π²/T²（5% 容差）；
 *   5. 减少动画时长两端同值且 ≤ 150ms。
 *   另含窄屏求解与高亮回落窗口两条自洽断言（见「几何自洽」「高亮回落窗口」用例）。
 *
 * 320vp 窄屏的真实情况（F1）：51×4 + 内边距 12 + 描边 2 = 218 轨道，
 * 218 + 10 间距 + 60 训练键 + 16×2 留白 = **恰好 320**。
 * **零余量**：任何尺寸上调（格宽、间距、留白、键径）都会立刻裁切，不是「还有 2vp 可花」。
 *
 * 分工：Tab 表与产物层上色（按滑块位置染色）读的是组件实现，在
 * `check-nav-wiring.test.mjs`；与本文件分开列账，避免测试依赖自己提交之外的文件。
 *
 * 5% 容差的口径：鸿蒙侧写四舍五入后的 T（0.36 / 0.20），安卓侧直接沿用 FlClash 的
 * k（311 / 1024），两者相差 2–4%，属规格明示的舍入，不是漂移。
 */
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')

const HARMONY_GEOMETRY = 'apps/harmony/entry/src/main/ets/common/utils/NavBarGeometry.ets'
const ANDROID_GEOMETRY =
  'apps/android/app/src/main/java/com/fittracker/app/ui/components/FtNavGeometry.kt'
const HARMONY_TOKENS = 'apps/harmony/entry/src/main/ets/common/styles/DesignTokens.ets'
const ANDROID_MOTION = 'apps/android/app/src/main/java/com/fittracker/app/ui/theme/FtMotion.kt'

const read = (relPath) => readFileSync(path.join(repoRoot, relPath), 'utf8')

/** 几何常量：鸿蒙 `static readonly X: number = 5` / 安卓 `const val X: Float = 5f`。 */
function parseHarmonyGeometry(source) {
  const map = new Map()
  const re = /static readonly ([A-Z0-9_]+): number = (-?[0-9.]+)/g
  for (const match of source.matchAll(re)) {
    map.set(match[1], Number(match[2]))
  }
  return map
}

function parseAndroidGeometry(source) {
  const map = new Map()
  const re = /const val ([A-Z0-9_]+): (?:Float|Int|Double) = (-?[0-9.]+)f?/g
  for (const match of source.matchAll(re)) {
    map.set(match[1], Number(match[2]))
  }
  return map
}

/** 鸿蒙弹簧：`static readonly NAV_SPRING_TRAVEL: ICurve = curves.springMotion(0.40, 0.85)`。 */
function parseHarmonySprings(source) {
  const map = new Map()
  const re = /static readonly (NAV_SPRING_[A-Z]+): ICurve = curves\.springMotion\(([0-9.]+), ([0-9.]+)\)/g
  for (const match of source.matchAll(re)) {
    map.set(match[1], { period: Number(match[2]), damping: Number(match[3]) })
  }
  return map
}

/** 安卓弹簧：`NAV_SPRING_TRAVEL_DAMPING` / `NAV_SPRING_TRAVEL_STIFFNESS`。 */
function parseAndroidSprings(source) {
  const map = new Map()
  const dampingRe = /const val (NAV_SPRING_[A-Z]+)_DAMPING = ([0-9.]+)f/g
  const stiffnessRe = /const val (NAV_SPRING_[A-Z]+)_STIFFNESS = ([0-9.]+)f/g
  for (const match of source.matchAll(dampingRe)) {
    map.set(match[1], { damping: Number(match[2]) })
  }
  for (const match of source.matchAll(stiffnessRe)) {
    const entry = map.get(match[1]) ?? {}
    entry.stiffness = Number(match[2])
    map.set(match[1], entry)
  }
  return map
}

const GEOMETRY_NAMES = [
  'BORDER',
  'CAPSULE_PAD',
  'CAPSULE_PAD_VERTICAL',
  'SLOT_WIDTH',
  'TRACK_HEIGHT',
  'INDICATOR_SIZE',
  'TAB_ICON_SIZE',
  'WORKOUT_ICON_SIZE',
  'BOTTOM_INSET',
  'WORKOUT_SIZE',
  'MIN_GAP',
  'SIDE_PADDING',
  'MAX_VIEWPORT',
  'MIN_SLOT_WIDTH',
  'TRACK_WIDTH',
  'TAB_COUNT',
  'TRACK_PRESS_SCALE',
  'INDICATOR_LIFT_SCALE',
  'MAX_OVERSHOOT',
  'DRAG_SLOP',
  'HIGHLIGHT_HOLD_BASE',
  'HIGHLIGHT_HOLD_MAX',
]

test('双端几何常量同名同值', () => {
  const harmony = parseHarmonyGeometry(read(HARMONY_GEOMETRY))
  const android = parseAndroidGeometry(read(ANDROID_GEOMETRY))

  for (const name of GEOMETRY_NAMES) {
    assert.ok(harmony.has(name), `鸿蒙 NavMetrics 缺少 ${name}`)
    assert.ok(android.has(name), `安卓 FtNavMetrics 缺少 ${name}`)
    assert.equal(
      harmony.get(name),
      android.get(name),
      `${name} 两端不一致：鸿蒙 ${harmony.get(name)} vs 安卓 ${android.get(name)}`,
    )
  }
})

test('几何自洽（F1）：轨道宽 = 4 格 + 描边 + 内边距；组 332；320dp 压格子后不裁切', () => {
  const m = parseHarmonyGeometry(read(HARMONY_GEOMETRY))
  const border = m.get('BORDER')
  const pad = m.get('CAPSULE_PAD')
  const slot = m.get('SLOT_WIDTH')
  const track = m.get('TRACK_WIDTH')
  const workout = m.get('WORKOUT_SIZE')
  const gap = m.get('MIN_GAP')
  const side = m.get('SIDE_PADDING')
  const maxViewport = m.get('MAX_VIEWPORT')
  const count = m.get('TAB_COUNT')

  // 390dp 参考值，改任何一个都要同步另一端与文档。
  // 2026-12-26 真机反馈去描边柔阴影（docs/ui/bottom-nav.md §0）：BORDER=0，
  // 原描边 1 并入内边距（6→7 / 5→6），轨道外尺寸与内容区不变。
  assert.equal(border, 0)
  assert.equal(pad, 7)
  assert.equal(m.get('CAPSULE_PAD_VERTICAL'), 6)
  assert.equal(slot, 62)
  assert.equal(track, 262)
  assert.equal(m.get('TRACK_HEIGHT'), 60)
  assert.equal(m.get('INDICATOR_SIZE'), 48)
  assert.equal(m.get('TAB_ICON_SIZE'), 22)
  assert.equal(m.get('WORKOUT_ICON_SIZE'), 32) // 2026-12-26 用户要求 26→32，圆钮 60 不变
  assert.equal(m.get('BOTTOM_INSET'), 22)
  assert.equal(workout, 60)
  assert.equal(gap, 10)
  assert.equal(side, 16)
  assert.equal(maxViewport, 440)

  // 轨道宽由格宽推导（不是第二个手写数）
  assert.equal(track, slot * count + border * 2 + pad * 2)
  // 内容宽恰好四格、内容高 = 60 − 2 − 10 = 48（恰为单 Tab 高 / 滑块直径）
  assert.equal(track - border * 2 - pad * 2, slot * count)
  assert.equal(m.get('TRACK_HEIGHT') - border * 2 - m.get('CAPSULE_PAD_VERTICAL') * 2, 48)

  // 组 = 轨道 + 间距 + 训练键 = 332；390 两侧各 29（整组居中）。
  // 注：F1 渲染图胶囊 flex 撑满左右 16；实现保留整组居中求解器，故两侧为 29。
  const group = track + gap + workout
  assert.equal(group, 332)
  assert.equal((390 - group) / 2, 29)

  // 窄屏（320）压格子：slot = (320 − 32 − 10 − 60 − 12 − 2) / 4 = 51，轨道 218，不裁切
  const narrowSlot = (320 - side * 2 - gap - workout - pad * 2 - border * 2) / count
  assert.equal(narrowSlot, 51)
  assert.ok(narrowSlot >= m.get('MIN_SLOT_WIDTH'), '压完仍须 ≥ 触控下限 44')
  const narrowTrack = narrowSlot * count + pad * 2 + border * 2
  assert.equal(narrowTrack, 218)
  assert.equal(narrowTrack + gap + workout + side * 2, 320, '320dp 必须恰好占满且不溢出')

  // 两组数字都要真的被实现成布局求解（不是只在测试里算）
  const harmonySource = read(HARMONY_GEOMETRY)
  const androidSource = read(ANDROID_GEOMETRY)
  assert.match(harmonySource, /export function resolveNavLayout\(availableWidth: number\): NavLayout \{/)
  assert.match(androidSource, /fun navResolveLayout\(availableWidth: Float\): NavLayout \{/)
  assert.match(harmonySource, /Math\.min\(availableWidth, NavMetrics\.MAX_VIEWPORT\)/, '鸿蒙必须按 440 封顶')
  assert.match(androidSource, /minOf\(availableWidth, FtNavMetrics\.MAX_VIEWPORT\)/, '安卓必须按 440 封顶')
})

test('按压态：滑块放大 1.06 后仍不得超出轨道上下沿（两端同值）', () => {
  // 2026-12-05 设计侧提的最后一个空白点：静止态与拖动态都有真机截帧证明「不出条」，
  // 按压态（lift 1.06）只截空了一次，一直停在「理论上不会」。
  // 这里把它变成机器判据：滑块放大后的高度必须仍小于轨道高，且上下各至少留 1vp 余量。
  // 为什么不在截屏里验：105ms 量级的按压峰值靠人肉截帧抓不稳，静态不等式比抓帧硬。
  const harmony = parseHarmonyGeometry(read(HARMONY_GEOMETRY))
  const android = parseAndroidGeometry(read(ANDROID_GEOMETRY))

  for (const [label, m] of [['鸿蒙', harmony], ['安卓', android]]) {
    const enlarged = m.get('INDICATOR_SIZE') * m.get('INDICATOR_LIFT_SCALE')
    const margin = (m.get('TRACK_HEIGHT') - enlarged) / 2
    assert.ok(
      margin >= 1,
      `${label}：滑块按压态 ${enlarged.toFixed(2)} 相对轨道 ${m.get('TRACK_HEIGHT')} 只剩 ${margin.toFixed(2)}vp 余量，不足 1vp（会读作顶到条顶）`
    )
  }

  // 两端必须算出同一个数字：50.88，上下各留 4.56vp
  const harmonyMargin = (harmony.get('TRACK_HEIGHT') -
    harmony.get('INDICATOR_SIZE') * harmony.get('INDICATOR_LIFT_SCALE')) / 2
  const androidMargin = (android.get('TRACK_HEIGHT') -
    android.get('INDICATOR_SIZE') * android.get('INDICATOR_LIFT_SCALE')) / 2
  assert.equal(Number(harmonyMargin.toFixed(2)), 4.56)
  assert.equal(Number(harmonyMargin.toFixed(2)), Number(androidMargin.toFixed(2)))
})

test('弹簧：k = 4π²/T² 且阻尼比两端一致', () => {
  const harmony = parseHarmonySprings(read(HARMONY_TOKENS))
  const android = parseAndroidSprings(read(ANDROID_MOTION))

  const names = ['NAV_SPRING_TRAVEL', 'NAV_SPRING_FOLLOW', 'NAV_SPRING_PRESS',
    'NAV_SPRING_LIFT', 'NAV_SPRING_JELLY', 'NAV_SPRING_TRACK']

  for (const name of names) {
    const h = harmony.get(name)
    const a = android.get(name)
    assert.ok(h, `鸿蒙 MotionTokens 缺少 ${name}`)
    assert.ok(a, `安卓 FtMotion 缺少 ${name} 的 DAMPING/STIFFNESS`)
    assert.equal(a.damping, h.damping, `${name} 阻尼比不一致`)
    const expected = (4 * Math.PI * Math.PI) / (h.period * h.period)
    const drift = Math.abs(a.stiffness - expected) / expected
    assert.ok(
      drift <= 0.05,
      `${name} 刚度偏差 ${(drift * 100).toFixed(1)}%（T=${h.period}s ⇒ k≈${expected.toFixed(1)}，安卓写 ${a.stiffness}）`,
    )
  }
})

test('高亮回落窗口：两端都有 highlightHoldMs 且共用同一组夹取常量', () => {
  const harmony = parseHarmonyGeometry(read(HARMONY_GEOMETRY))
  const android = parseAndroidGeometry(read(ANDROID_GEOMETRY))
  assert.equal(harmony.get('HIGHLIGHT_HOLD_BASE'), 220)
  assert.equal(harmony.get('HIGHLIGHT_HOLD_MAX'), 400)

  const harmonySource = read(HARMONY_GEOMETRY)
  const androidSource = read(ANDROID_GEOMETRY)
  // 两端都必须真的把这个函数实现出来，并且夹取用的是那两个常量（不是散落的字面量）。
  assert.match(harmonySource, /export function highlightHoldMs\(slotDelta: number\): number \{/)
  assert.match(androidSource, /fun highlightHoldMs\(slotDelta: Float\): Float \{/)
  for (const [label, source] of [['鸿蒙', harmonySource], ['安卓', androidSource]]) {
    const body = source.slice(source.indexOf('highlightHoldMs('))
    assert.ok(
      body.includes('HIGHLIGHT_HOLD_BASE') && body.includes('HIGHLIGHT_HOLD_MAX'),
      `${label} highlightHoldMs 必须夹取到 HIGHLIGHT_HOLD_BASE..HIGHLIGHT_HOLD_MAX`,
    )
  }
})

test('选中染色归属：两端都有「滑块位置 → 那一格」的纯函数，且都夹取到 Tab 范围', () => {
  const harmonySource = read(HARMONY_GEOMETRY)
  const androidSource = read(ANDROID_GEOMETRY)
  assert.match(harmonySource, /export function litTabIndex\(position: number\): number \{/)
  assert.match(androidSource, /fun navLitTabIndex\(position: Float\): Int =/)
  // 两端都必须：先取整、再夹到 [0, TAB_COUNT-1]
  const harmonyBody = harmonySource.slice(harmonySource.indexOf('export function litTabIndex'))
  const androidBody = androidSource.slice(androidSource.indexOf('fun navLitTabIndex'))
  assert.match(harmonyBody, /Math\.round\(position\)/)
  assert.match(androidBody, /roundToInt\(\).coerceIn\(0, FtNavMetrics\.TAB_COUNT - 1\)/)
  // 产物层（组件是否按位置上色）在 `check-nav-wiring.test.mjs`，不在本文件。
})

test('减少动画时长两端同值且不超过 150ms', () => {
  const harmony = /DURATION_NAV_REDUCED: number = ([0-9]+)/.exec(read(HARMONY_TOKENS))
  const android = /DURATION_NAV_REDUCED = ([0-9]+)/.exec(read(ANDROID_MOTION))
  assert.ok(harmony, '鸿蒙 MotionTokens 缺少 DURATION_NAV_REDUCED')
  assert.ok(android, '安卓 FtMotion 缺少 DURATION_NAV_REDUCED')
  assert.equal(harmony[1], android[1])
  assert.ok(Number(harmony[1]) <= 150)
})
