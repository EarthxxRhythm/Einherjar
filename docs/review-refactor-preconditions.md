# 回顾页重构 · 开工前置条件

> 来源：2026-12-06 P0 spike（伪 3D 序列帧可行性 + 数据形状核实），PRD v0.4。
> 本文只记录「开工前必须先满足」与「已被实测推翻的旧假设」，避免实现阶段重新论证或沿用错误前提。

## 一、已被实测推翻的前提（不要再用旧数字决策）

| 旧前提 | 实测 | 结论 |
| --- | --- | --- |
| 三模式 × 3D 会炸包体 | 1024px × 24 帧 × WebP q90 = **0.30MB**；三模式 **0.91MB**；512px 三模式 **0.48MB**；现 HAP 45.5MB | 包体**不是**约束。决策依据改为「用户能否辨认三种着色」，属表达力问题而非成本问题 |

PRD 里的「24 帧 × 1 模式 1.2–3.6MB」基本是 PNG 数字，已按实测更正。**不要用 PNG 体积做任何可行性判断。**

**上表数字的复现口径**（换版本/换参数就对不上，别当成「体积常数」）：

- 编码器：Pillow 13.0.0 + libwebp 1.6.0；
- WebP 参数：RGBA 保留 alpha、透明底、`quality=90`、`method=6`、`alpha_quality` 取默认（100）、**非无损**；
- PNG 对照：RGBA + `optimize=True`（透明底）；深底行是先把 alpha 合成到 `#13171B` 再编码；
- `1024px × 24 帧 = 0.30MB` 是**外推**：实测 3 帧（0°/120°/240°）单帧均 12.7KB × 24，不是 24 帧全渲染实测；512/384 两组是 24 帧逐帧实测。

## 二、开工前必须先补齐的三项

### 1. `totalReps` 聚合缺失（两端各新增一处）
现在只有 `weight × reps`、`estimateOneRepMax`、`bestReps`，**没有 `sum(reps)`**。A 卡要展示「次数」就必须先有这个聚合。

### 2. 量纲口径要重写（不是改后缀）
`totalVolume` 的实际量纲是 **kg × 次**，但 UI 已把它标成 `kg`（`ReviewDashboardService.ets:162`）。设计稿要展示「吨」，因此：

- 展示层需 `/1000`，并且**口径必须写清**；
- 否则会出现「本周 2500 kg」→「2.5 吨」这种**数值对、语义漂**的文案——表面换算正确，但用户理解的是「重量」而数据是「容量」。

### 3. `weeklyTrendLimit` 与设计不一致
现值为 `6`，A 卡需要 **7 周**。实现时改成 7 或参数化。

## 三、归入实现阶段的风险（不在开工前置范围）

- **视觉质量**：开源模型 8 组粗略人形，能否让用户辨认出「在练哪块肌肉」；
- **交互手感**：手势与帧的映射、惯性吸附、帧率下限 ≥55fps。

## 四、资产许可（2026-12-06 已复核原文，结论如下）

候选：BodyParts3D / Z-Anatomy / MakeHuman。三者的**许可名称与版本**、**传染性范围**、**商用与署名**如下。每条的置信度按实际读到的材料标注，不拉平。

### 4.1 复核结果（读到了什么）

| 候选 | 许可（名称 + 版本） | 原文出处 | 置信度 |
| --- | --- | --- | --- |
| **MakeHuman** | 资产 **CC0 1.0 Universal**；源码 **AGPL-3.0** | `makehumancommunity/makehuman` 仓库 `LICENSE.md` 全文（B/C/D 节） | **读了原文** |
| **Z-Anatomy** | 模型资产 **CC BY-SA 4.0**；应用代码 **GPL-3.0** | 代码：`LluisV/Z-Anatomy/LICENSE` 全文是 GPLv3；资产：`LluisV/Z-Anatomy-Sample/README.md` 全文只有一行 `CC-BY-SA 4.0`（仓库内**没有** `LICENSE.ASSETS` / `CREDITS` 一类文件） | **只看到一行摘要**（代码许可读了原文） |
| **BodyParts3D** | **两处原文互相矛盾**：① bp3d 自家页写 `CC-BY SA 2.1JP`；② 它自己链接的 LSDB 许可页（`Last updated : 2025/02/27`）写 **CC BY 4.0 International** | ① `lifesciencedb.jp/bp3d/info/` 第 3.4 节：「Users can copy modify and disseminate both contour data and rendered image under the license CC-BY SA 2.1JP」；② `dbarchive.biosciencedbc.jp/en/bodyparts3d/lic.html`：「The license for this database is specified in the Creative Commons Attribution 4.0 International」，署名串为 `BodyParts3D, © The Database Center for Life Science licensed under CC Attribution 4.0 International` | **两页都读了原文，但结论冲突** → 不可直接采信 |

### 4.2 三个必答问题

**(a) CC BY-SA 的传染性范围：只对模型衍生，还是对「包含它的软件」？**

只对**许可作品及其二次的著作物**，**不传染到 App 源码**。依据是原文，不是印象：

- CC BY-SA 2.1 JP 第 1 条「二次的著作物」的定义（`creativecommons.org/licenses/by-sa/2.1/jp/legalcode` 日文本）明文把「編集著作物又はデータベースの著作物…を構成する著作物」排除在二次的著作物之外——即「把作品汇编进一个集合」不产生改编；
- CC BY-SA 4.0 §1(a) 的 Adapted Material 同样只覆盖「被翻译/改动/编排/转换」的材料。

所以：把帧图或模型文件作为资源打进 App，App 的源码不因此变成 BY-SA、也不需要开源；但**那些资源文件本身**（含我们改过的模型）仍然是 BY-SA。

**(b) 渲染出来的序列帧（图像）算不算衍生品？**

- **BodyParts3D：明写算。** 它是三候选里唯一明文覆盖渲染图的：「...both contour data and **rendered image** under the license CC-BY SA 2.1JP」；
- **通用解读：算。** 4.0 §1(a) 的 `transformed` 涵盖「由模型生成图像」；但无判例，这条是解读不是裁决；
- **MakeHuman：反向明写不算它的责任。** `LICENSE.md` D 节把 `Renderings` / `Screenshots` 明确列为输出者自己的数据，项目方不作任何主张。

业务后果要说清（这条比法律风险更值钱）：若资产是 BY-SA，**我们渲染出的 24 帧必须按同许可发布**，竞争对手可以合法复用整套帧——包括我们对肌群着色、光照的处理。这是「资产可独占性」风险。要独占，只有 CC0 或完全自制两条路。

**(c) 商用 / 署名 / 署名写在哪里**

| | 商用 | 是否需署名 | 署名写在哪 |
| --- | --- | --- | --- |
| CC0 1.0（MakeHuman 资产） | 允许 | **不需要**（弃权） | — |
| CC BY-SA 4.0（Z-Anatomy 模型） | 允许 | **需要** | 应用内「关于 → 开源许可/致谢」页即可 |
| CC BY-SA 2.1 JP 或 CC BY 4.0（BodyParts3D） | 允许 | **需要**，且是**限定字符串** | 同上，但字符串取决于到底适用哪一版许可 |

署名为什么不用上商店页：4.0 §3(a)(2) 明写「You may satisfy the conditions in Section 3(a)(1) in any reasonable manner based on the medium, means, and context」，应用内许可页即满足；§3(a)(1) 要求的是作者、版权声明、许可声明、免责声明、原文链接五项。商店页只是加分项。

⚠️ BodyParts3D 的坑：两处页面给了两个不同的许可，**署名串也跟着不同**（CC 4.0 的限定串是上面那一条）。用错串等于没署名。

### 4.3 推荐

**推荐 MakeHuman 资产（CC0 1.0）+ 自制肌群分组。**

理由一句话：三候选里只有它能让我们对渲染出的序列帧保留独占权（原文 D 节明列 Renderings/Screenshots 不作任何主张），而本项目需要的恰好是一个可自由着色的裸网格，不需要解剖学词条库；代价是肌群分组与质感必须自己做——这正是 §三 里那 3–6 人日，它不会因为换了开源模型而消失。

若最终判定「必须是解剖级肌肉块，简化人形不可接受」：那就只能走 **Z-Anatomy（CC BY-SA 4.0）**，并同时接受两件事——帧图同许可（对手可复用）、上游许可链需向作者确认（见 4.4）。

### 4.4 仍待解决（选错候选会变成阻塞）

1. **BodyParts3D 许可冲突未解**：要选它，先向 DBCLS 要一句书面答复，问三个问题——适用 CC BY-SA 2.1 JP 还是 CC BY 4.0？渲染图是否同许可？署名串用哪一条？
2. **Z-Anatomy 资产许可只有一行 README**，且与代码 GPL-3.0 并存。要选它，向作者确认：模型资产的许可、是否衍生自 BodyParts3D（若是，上游义务会叠加）、要求署名的字符串。
3. 本节是**可执行的工程许可判断，不是法律意见**；三条结论都指向「先确认再选型」，只有 MakeHuman 那条可以直接开工。
