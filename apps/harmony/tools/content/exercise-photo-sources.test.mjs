//
// exercise-photo-sources / build-exercise-gifs-photo 的回归测试。
//
// 背景：内容库 119 条动作，演示素材为 AI 生成原创插画 GIF（深色背景、目标肌红色、
// 姿势三档画幅），产物在 rawfile/exercise-gifs-photo/*.gif（目录名沿用旧实拍套系，
// 免改 catalog/同步脚本路径），由 ExerciseGifCatalog 消费。旧 free-exercise-db
// 实拍套系（101 条）已整体替换；exercise-photo-sources.json 映射表保留作历史来源登记，
// 不再是素材全集（鸟狗式等旧缺口已由 AI 素材补齐）。
//
// 为什么这么测：映射表是人工核对的**数据契约**，素材是**离线产物**——两者都容易在
// 后续维护中悄悄漂移（改了映射忘了重跑、删了素材忘了改映射）。因此断言落在
// 「映射 <-> 素材文件 <-> catalog 表」三方一致与关键解析语义上，而不是跑一遍下载
// （那需要网络与限流，不适合作为门禁）。
//
// 覆盖的三个真实风险：
//   1. 映射条目指向不存在的素材文件（消费端会回退，缺口被静默掩盖）
//   2. catalog 的实拍组与映射表脱节（新增映射但没重新生成 catalog）
//   3. 旧线稿组被重新引入，或解析顺序退回「线稿优先」（老动作退化成占位块）
//
// 与 ohosTest 的 ExerciseGifCatalog.test.ets 分工：那边验证 ArkTS 解析函数的运行时语义，
// 这边验证构建期数据与磁盘产物的一致性——两边都不能省。
//
// 运行：node --test tools/content/exercise-photo-sources.test.mjs

import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { dirname, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const scriptDir = dirname(fileURLToPath(import.meta.url))
const harmonyRoot = resolve(scriptDir, '../..')
const repoRoot = resolve(harmonyRoot, '../..')

const MAP_PATH = resolve(scriptDir, 'exercise-photo-sources.json')
const CATALOG_PATH = resolve(harmonyRoot, 'entry/src/main/ets/shared/services/ExerciseGifCatalog.ets')
const JSONL_PATH = resolve(harmonyRoot, 'content/exercises/exercises.zh-CN.jsonl')
const PHOTO_DIR = resolve(harmonyRoot, 'entry/src/main/resources/rawfile/exercise-gifs-photo')

/** 内容库 exerciseId(ex_xxx_yyy) -> 素材文件名(xxx-yyy)，与 catalog 实现同一规则。 */
function gifIdOf(exerciseId) {
  return exerciseId.replace(/^ex_/, '').replace(/_/g, '-')
}

const map = JSON.parse(readFileSync(MAP_PATH, 'utf8'))
const usable = map.sources.filter((s) => s.available !== false && s.fedbId)
const skipped = map.sources.filter((s) => s.available === false || !s.fedbId)
const catalogSrc = readFileSync(CATALOG_PATH, 'utf8').replace(/\r\n/g, '\n')
const lib = readFileSync(JSONL_PATH, 'utf8').trim().split('\n').map((l) => JSON.parse(l))
const libById = new Map(lib.map((e) => [e.exerciseId, e]))
const photoFiles = new Set(readdirSync(PHOTO_DIR).map((f) => f.replace(/\.gif$/, '')))

/** 从 catalog 源码里取出某个分组的 gifId -> names。 */
function parseGroups(marker) {
  const start = catalogSrc.indexOf(marker)
  assert.ok(start >= 0, 'catalog 中未找到分组: ' + marker)
  // marker 后紧跟类型标注 ExerciseGifGroup[]，其 [] 不是数组本体，须从 '= [' 起取。
  const open = catalogSrc.indexOf('= [', start) + 2
  assert.ok(open > 1, 'catalog 分组未找到数组起点: ' + marker)
  let depth = 0, end = -1
  for (let p = open; p < catalogSrc.length; p++) {
    if (catalogSrc[p] === '[') depth++
    else if (catalogSrc[p] === ']') { depth--; if (depth === 0) { end = p; break } }
  }
  const body = catalogSrc.slice(open, end + 1)
  const out = []
  for (const m of body.matchAll(/\{\s*gifId:\s*'([^']+)',\s*names:\s*\[([^\]]*)\]/g)) {
    out.push({
      gifId: m[1],
      names: m[2].split(',').map((s) => s.trim().replace(/^'/, '').replace(/'$/, '').trim()).filter(Boolean),
    })
  }
  return out
}

const photoGroups = parseGroups('EXERCISE_PHOTO_GIF_GROUPS: ExerciseGifGroup[] = [')

const findIn = (groups, name) => {
  for (const g of groups) if (g.names.indexOf(name) >= 0) return g.gifId
  return ''
}
/**
 * 与 catalog 的 resolveDemoSource 同构：只查实拍组，未命中回退默认素材。
 *
 * 旧「线稿组」已于 2026-10-28 停用（素材授权不成立、文件已移除）。若它被重新引入，
 * 下列断言会立刻变红——那种回归会让「杠铃划船」「腿弯举」等动作解析到不存在的文件，
 * 动作库卡片退化成占位图标。
 */
const resolveSource = (name) => {
  const n = String(name).trim()
  if (!n) return 'exercise-gifs-photo/barbell-deadlift.gif'
  const hit = findIn(photoGroups, n)
  if (hit) return 'exercise-gifs-photo/' + hit + '.gif'
  return 'exercise-gifs-photo/barbell-deadlift.gif'
}

test('映射表的每条可用条目都能在内容库里找到，且互不重复', function () {
  const seen = new Set()
  for (const s of usable) {
    assert.ok(libById.has(s.exerciseId), '内容库无此 exerciseId: ' + s.exerciseId)
    assert.ok(!seen.has(s.exerciseId), 'exerciseId 重复: ' + s.exerciseId)
    seen.add(s.exerciseId)
  }
  // 跳过的条目必须写明原因，避免「静默缺失」被当成已完成。
  for (const s of skipped) {
    assert.ok(s.note && s.note.length > 0, '标记 unavailable 的条目缺少原因说明: ' + s.exerciseId)
  }
  assert.ok(usable.length >= 101, '可用映射条目数异常偏少: ' + usable.length)
})

test('每条映射对应一个真实存在的素材文件，素材目录共 119 个', function () {
  const missing = usable.filter((s) => !photoFiles.has(gifIdOf(s.exerciseId))).map((s) => gifIdOf(s.exerciseId))
  assert.deepEqual(missing, [], '映射有、素材文件缺失: ' + missing.join(', '))
  // AI 素材全集 119 个，旧映射表（101 条）只是其子集，不再要求一一对应。
  assert.equal(photoFiles.size, 119, '素材目录应有 119 个 GIF，实际 ' + photoFiles.size)
})

test('catalog 共 119 条且覆盖旧映射表全部条目', function () {
  assert.equal(photoGroups.length, 119,
    `catalog 应有 119 条，实际 ${photoGroups.length} 条`)
  const catalogIds = new Set(photoGroups.map((g) => g.gifId))
  const missing = usable.map((s) => gifIdOf(s.exerciseId)).filter((id) => !catalogIds.has(id))
  assert.deepEqual(missing, [], 'catalog 缺旧映射表条目: ' + missing.join(', '))
  const noFile = [...catalogIds].filter((id) => !photoFiles.has(id))
  assert.deepEqual(noFile, [], 'catalog 指向不存在的素材文件: ' + noFile.join(', '))
})

test('catalog 实拍组的每个条目都至少有一个中文名', function () {
  for (const g of photoGroups) {
    assert.ok(g.names.length > 0, '实拍组条目无中文名: ' + g.gifId)
    assert.ok(g.names[0].trim().length > 0, '实拍组条目首个中文名为空: ' + g.gifId)
  }
})

test('旧线稿组已被移除，解析只落单一实拍目录', function () {
  // 线稿组（Gym Visual 素材）授权链条不成立，已整体撤下。若它被重新引入，
  // 下面这些曾经「线稿优先」的名字会解析到不存在的文件，动作库退化成占位图标。
  assert.ok(!catalogSrc.includes('EXERCISE_GIF_GROUPS: ExerciseGifGroup[] = ['),
    'catalog 仍保留独立的线稿解析组，会再次截走本可用的实拍素材')
  assert.equal(resolveSource('杠铃划船'), 'exercise-gifs-photo/bent-over-barbell-row.gif')
  assert.equal(resolveSource('腿弯举'), 'exercise-gifs-photo/lying-leg-curls.gif')
  assert.equal(resolveSource('深蹲'), 'exercise-gifs-photo/barbell-squat.gif')
  assert.equal(resolveSource('杠铃卧推'), 'exercise-gifs-photo/barbell-bench-press.gif')
  assert.equal(resolveSource('绳索夹胸'), 'exercise-gifs-photo/cable-chest-fly.gif')
})

test('实拍兜底：线稿未覆盖的动作解析到实拍目录', function () {
  assert.equal(resolveSource('罗马尼亚硬拉'), 'exercise-gifs-photo/romanian-deadlift.gif')
  assert.equal(resolveSource('农夫走'), 'exercise-gifs-photo/farmers-carry.gif')
  assert.equal(resolveSource('死虫式'), 'exercise-gifs-photo/dead-bug.gif')
})

test('未命中与空串回退到默认演示素材（且该文件必须真实存在）', function () {
  // 回退目标若指向不存在的文件，消费端会二次落空、只剩占位图。
  assert.equal(resolveSource('不存在的动作名'), 'exercise-gifs-photo/barbell-deadlift.gif')
  assert.equal(resolveSource(''), 'exercise-gifs-photo/barbell-deadlift.gif')
  assert.equal(resolveSource('   '), 'exercise-gifs-photo/barbell-deadlift.gif')
  assert.ok(existsSync(resolve(PHOTO_DIR, 'barbell-deadlift.gif')),
    'catalog 的 DEFAULT_EXERCISE_GIF_ID 在 photo 目录中不存在，回退会失效')
})

test('内容库覆盖率 119/119 全覆盖', function () {
  let hit = 0
  const miss = []
  for (const e of lib) {
    const n = e.nameZh.trim()
    if (findIn(photoGroups, n)) hit++
    else miss.push(e.exerciseId + '/' + e.nameZh)
  }
  assert.equal(lib.length, 119, '内容库应有 119 条，实际 ' + lib.length)
  assert.equal(hit, 119,
    `覆盖率 ${hit}/119；未覆盖: ${miss.join(', ')}`)
  assert.deepEqual(miss, [], '应全覆盖（含旧缺口鸟狗式），未覆盖: ' + miss.join(', '))
})

test('素材目录常量与磁盘内容一致', function () {
  // 目录名是 catalog 的导出常量，若被改名而素材未迁移会全线失效。
  assert.ok(catalogSrc.includes("export const PHOTO_GIF_DIRECTORY: string = 'exercise-gifs-photo/'"),
    'PHOTO_GIF_DIRECTORY 常量缺失或与素材目录不符')
  assert.ok(catalogSrc.includes("export const DEMO_GIF_DIRECTORY: string = 'exercise-gifs-photo/'"),
    'DEMO_GIF_DIRECTORY 必须与 PHOTO_GIF_DIRECTORY 同值（线稿目录已撤下）')
  assert.ok(!catalogSrc.includes("'exercise-gifs-onpage/'"),
    'catalog 仍在引用已移除的线稿目录')
  assert.ok(existsSync(PHOTO_DIR), '实拍素材目录不存在')
  assert.equal(photoFiles.size, photoGroups.length,
    `素材目录 ${photoFiles.size} 个文件 vs catalog 实拍组 ${photoGroups.length} 条`)
  assert.ok(photoGroups.length > 0, '分组解析结果为空，catalog 结构可能已变')
  assert.ok(!catalogSrc.includes("'exercise-gifs-onpage/'"),
    'catalog 仍在引用已移除的线稿目录')
})

test('映射表声明了素材来源与授权口径', function () {
  // 项目原则：不引入未经授权的素材，接入时须登记来源与许可。
  const readme = (map._readme || []).join(' ')
  assert.ok(readme.includes('free-exercise-db'), '映射表未声明素材来源')
  assert.ok(readme.includes('Unlicense'), '映射表未声明许可类型')
  assert.ok(readme.includes('coverSourceLabel'), '映射表未记录接入时需登记来源字段')
  // 每条可用条目的 fedbId 都应非空（空值会让构建脚本静默跳过）。
  for (const s of usable) {
    assert.ok(s.fedbId && s.fedbId.length > 0, '可用条目缺少 fedbId: ' + s.exerciseId)
  }
})

test('素材是 3 秒循环 GIF（AI 插画套系，119 条一致）', function () {
  // 现有素材为 AI 生成原创插画 GIF（见文件头），整套统一为 3.00s / 6 帧循环。
  // 这里按 GIF 规范逐块解析（跳过图像数据子块）而不是全文扫 21 F9 04——后者会把
  // LZW 压缩数据里的巧合字节当成 GCE，误报成超长停顿（straight-arm-pulldown.gif 实测）。
  const EXPECTED_SECONDS = 3.0
  const EXPECTED_FRAMES = 6

  function readGifTiming(file) {
    const buf = readFileSync(resolve(PHOTO_DIR, file))
    let i = 13
    const lsdPacked = buf[10]
    if (lsdPacked & 0x80) i += 3 * (1 << ((lsdPacked & 0x7) + 1))
    const skipSubBlocks = () => {
      while (i < buf.length) {
        const n = buf[i++]
        if (n === 0) break
        i += n
      }
    }
    let ms = 0
    let blocks = 0
    while (i < buf.length) {
      const b = buf[i]
      if (b === 0x3b) break
      if (b === 0x21) {
        const label = buf[i + 1]
        i += 2
        if (label === 0xf9) {
          ms += buf.readUInt16LE(i + 2) * 10
          blocks++
        }
        skipSubBlocks()
      } else if (b === 0x2c) {
        i += 10
        const imagePacked = buf[i - 1]
        if (imagePacked & 0x80) i += 3 * (1 << ((imagePacked & 0x7) + 1))
        i++ // LZW minimum code size
        skipSubBlocks()
      } else {
        break
      }
    }
    return { seconds: ms / 1000, blocks }
  }

  const gifFiles = [...photoFiles].map((f) => f + '.gif')
  assert.ok(gifFiles.length > 0, '没有可检查的素材文件')

  const deviations = []
  const noFrame = []
  for (const file of gifFiles) {
    const t = readGifTiming(file)
    if (t.blocks === 0) noFrame.push(file)
    if (Math.abs(t.seconds - EXPECTED_SECONDS) > 0.12 || t.blocks !== EXPECTED_FRAMES) {
      deviations.push(`${file} 实际 ${t.seconds.toFixed(2)}s / ${t.blocks} 帧，期望 ${EXPECTED_SECONDS.toFixed(2)}s / ${EXPECTED_FRAMES} 帧`)
    }
  }
  assert.deepEqual(noFrame, [], '存在没有任何帧块的 GIF')
  assert.deepEqual(deviations, [], `这些素材的时长/帧数不符合 3s 循环：\n  ` + deviations.join('\n  '))
})

test('showcase 目录（存在时）：GIF 帧块 ≥16 且尺寸 480', function (t) {
  // showcase 产物是可选产出（--profile showcase 单独跑），目录不存在/为空时跳过，不新增失败。
  const SHOWCASE_DIR = resolve(repoRoot, 'test_run/showcase-gifs')
  if (!existsSync(SHOWCASE_DIR)) { t.skip('showcase 目录不存在（未跑过 --profile showcase），跳过'); return }
  const gifs = readdirSync(SHOWCASE_DIR).filter((f) => f.toLowerCase().endsWith('.gif'))
  if (gifs.length === 0) { t.skip('showcase 目录为空，跳过'); return }
  for (const f of gifs) {
    const buf = readFileSync(resolve(SHOWCASE_DIR, f))
    assert.equal(buf.readUInt16LE(6), 480, f + ' 宽度应 480（showcase 规格）')
    let blocks = 0
    for (let i = 0; i < buf.length - 8; i++) {
      if (buf[i] === 0x21 && buf[i + 1] === 0xf9 && buf[i + 2] === 0x04) blocks++
    }
    assert.ok(blocks >= 16, f + ' 帧块 ' + blocks + ' 应 ≥16（插帧生效，非 2 帧乒乓）')
  }
})
