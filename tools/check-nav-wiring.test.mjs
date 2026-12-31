#!/usr/bin/env node
/**
 * check-nav-wiring.test.mjs —— 底部导航「接线层」断言：产物组件是否按规格接线。
 *
 * 为什么与 `check-nav-parity.test.mjs` 分开（2026-12-06）：
 *   前者只读**几何 / 弹簧 / 路由常量**，那些文件与它同批入库，任何 sha 上都能独立跑通；
 *   本文件读的是**组件实现**（`BottomTabBar.ets` / `FtBottomTabBar.kt`）。两类文件经常
 *   分两笔提交，混在一个文件里就会出现「测试依赖于自己提交之外的文件」——那正是
 *   2026-12-05 `FtNavGeometryTest.kt` 读 `FtMotion` nav 常量踩过的坑，同一个坑不该踩两次。
 *
 * 分工口径：
 *   - `check-nav-parity` 守**数值与公式**（几何常量、弹簧换算、夹取窗口）；
 *   - 本文件守**接线**（按滑块位置上色、Tab 表四项且不含 workout）。
 *
 * 判据全部读源码字面量，不执行任何一端、不触设备。
 */
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')

const HARMONY_BAR = 'apps/harmony/entry/src/main/ets/components/BottomTabBar.ets'
const ANDROID_BAR = 'apps/android/app/src/main/java/com/fittracker/app/ui/components/FtBottomTabBar.kt'
const ANDROID_ROUTES = 'apps/android/app/src/main/java/com/fittracker/app/nav/FtRoutes.kt'
const HARMONY_TOKENS = 'apps/harmony/entry/src/main/ets/common/styles/DesignTokens.ets'
const ANDROID_COLOR = 'apps/android/app/src/main/java/com/fittracker/app/ui/theme/FtColor.kt'
const ANDROID_SHELL = 'apps/android/app/src/main/java/com/fittracker/app/ui/FtApp.kt'
const HARMONY_SHELL = 'apps/harmony/entry/src/main/ets/app/PencilAppShell.ets'

const read = (relPath) => readFileSync(path.join(repoRoot, relPath), 'utf8')

test('染色归属（产物层）：两端都只按滑块位置上色，不按提交值上色', () => {
  // 按提交值上色时，拖动过程中会出现「两枚纯白」——这是最容易被写回去的一步。
  for (const [label, file, pattern] of [
    ['鸿蒙', HARMONY_BAR, /iconColor\(BOTTOM_TAB_ITEMS\.indexOf\(item\)\)/],
    ['安卓', ANDROID_BAR, /tint = if \(index == litIndex\) FtColor\.navActive else FtColor\.navInactive/],
  ]) {
    assert.match(read(file), pattern, `${label} 头像必须按滑块位置染色`)
  }
})

test('Tab 表：两端都是 home/plan/review/profile 四项，且都不含 workout', () => {
  const harmonyBar = read(HARMONY_BAR)
  const harmonyTabs = [...harmonyBar.matchAll(/createBottomTabItem\('([a-zA-Z]+)'/g)].map((m) => m[1])
  assert.deepEqual(harmonyTabs, ['home', 'plan', 'review', 'profile'])

  const androidRoutes = read(ANDROID_ROUTES)
  // 按 `FtRoute(` 切块逐个看：条目跨行且参数顺序不固定，正则套多行不可靠。
  const androidTabs = androidRoutes
    .split('FtRoute(')
    .slice(1)
    .filter((block) => /\bisTab = true\b/.test(block))
    .map((block) => /^"([a-zA-Z]+)"/.exec(block)?.[1])
    .filter(Boolean)
  assert.deepEqual(androidTabs, ['home', 'plan', 'review', 'profile'])
  assert.ok(!androidTabs.includes('workout'), 'workout 不得回到 Tab 表')
})

test('去描边柔阴影（2026-12-26）：两端底栏不画 border，阴影为 0 12 32', () => {
  // 用户真机反馈：边界不要描边、靠柔阴影。守住别把 1px 白边写回去。
  assert.ok(!read(HARMONY_BAR).includes('.border('), '鸿蒙底栏不得再画描边')
  assert.ok(!read(ANDROID_BAR).includes('.border('), '安卓底栏不得再画描边')
  const androidBar = read(ANDROID_BAR)
  // 胶囊黑 45%（alpha 115，2026-12-27 可见性反馈加深）/ 训练绿 20%（alpha 51），blur 32、offsetY 12
  assert.match(androidBar, /32\.dp\.toPx\(\), 0f, 12\.dp\.toPx\(\),\s+(?:\/\/[^\n]*\n\s+)?android\.graphics\.Color\.argb\(115, 0, 0, 0\)/)
  assert.match(androidBar, /32\.dp\.toPx\(\), 0f, 12\.dp\.toPx\(\),\s+android\.graphics\.Color\.argb\(51, 80, 236, 167\)/)
  const tokens = read(HARMONY_TOKENS)
  assert.match(tokens, /NAV: ShadowConfig = \{[\s\S]*?radius: 32,[\s\S]*?color: 'rgba\(0,0,0,0\.45\)',\s+offsetX: 0,\s+offsetY: 12/)
  assert.match(tokens, /NAV_WORKOUT: ShadowConfig = \{\s+radius: 32,\s+color: 'rgba\(80,236,167,0\.20\)',\s+offsetX: 0,\s+offsetY: 12/)
})

test('可见性（2026-12-27）：胶囊 0.82、未选中 72% 白、双端壳层底部 scrim 同几何', () => {
  // 回顾页反馈底栏看不清：不回退描边，靠提不透明度 + 图标提亮 + scrim 压暗滚入内容。
  assert.match(read(HARMONY_TOKENS), /NAV_CAPSULE_FILL: string = 'rgba\(40,46,52,0\.82\)'/)
  assert.match(read(ANDROID_COLOR), /navCapsuleFill: Color = Color\(FtColorUtil\.rgba\(40, 46, 52, 0\.82\)\)/)
  assert.match(read(HARMONY_TOKENS), /NAV_INACTIVE: string = 'rgba\(255,255,255,0\.72\)'/)
  assert.match(read(ANDROID_COLOR), /navInactive: Color = Color\(FtColorUtil\.rgba\(255, 255, 255, 0\.72\)\)/)
  // scrim：高 132、页色 0 → 45%（0.55 处）→ 88%（底），双端同值。
  const androidShell = read(ANDROID_SHELL)
  assert.match(androidShell, /\.height\(132\.dp\)/)
  assert.match(androidShell, /0\.55f to FtColor\.bg\.copy\(alpha = 0\.45f\)/)
  assert.match(androidShell, /1f to FtColor\.bg\.copy\(alpha = 0\.88f\)/)
  const harmonyShell = read(HARMONY_SHELL)
  assert.match(harmonyShell, /\? 0 : 132\)/)
  assert.match(harmonyShell, /\['rgba\(15,15,15,0\.45\)', 0\.55\]/)
  assert.match(harmonyShell, /\['rgba\(15,15,15,0\.88\)', 1\]/)
})
