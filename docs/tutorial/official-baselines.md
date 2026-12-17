---
title: 官方基线清单：官方值、我们的复现、能不能直接比
parent: 评测教程
nav_order: 4
---

# 官方基线清单

> 用途：伙伴模型跑完后，回答“比官方好多少”。
> 结论先说：**不能拿伙伴分数直接减官方榜单值。** 先减“我们同栈复现的官方 ckpt”，
> 再加“我们复现与官方的校准偏移”。
> 数据截至 2026-12-01；官方值来自 **2026-11-20** 榜单快照。

---

## 一、官方值从哪来

| 项 | 地址 / 值 |
|---|---|
| 榜单页 | <https://robotwin-platform.github.io/leaderboard> |
| 官方 JSON | <https://robotwin-platform.github.io/data/robotwin_leaderboard.json> |
| 本仓快照 | `docs/data/official/robotwin_leaderboard_2026-11-20.json` |
| 快照版本 | board updated 2026-11-20；37 entries × 50 tasks |
| 训练口径 | 50 demo_clean × 50 tasks = 2,500 demos |
| 评测口径 | 100 trials/task；Easy = demo_clean，Hard = demo_randomized |
| 接口 | XPolicyLab standard interface |
| 排名 | 50 task 平均；Easy / Hard 分开 |

刷新流程：

1. 官方 JSON 更新后，换快照文件，文件名带日期。
2. 跑 `python3 scripts/ci/calibration_row.py --entry <id> --task <task> --official-only`
   复核锚点（ACT 58 / DP 54 / X-VLA 100 / 67.96 等）。
3. 提 PR；历史版本留在 git，引用必须带快照日期。

为什么入库快照而不是每次现抓：榜单会变，分数引用了哪一版必须能追；CI 也不该依赖外网。

---

## 二、清单

只列我们接过或计划接的模型；完整 37 条看快照。

| 模型 | 作者 ckpt | 官方 click_bell Easy | 官方 50-task Easy / Hard | 我们同栈复现 | 差额 | 能不能直接比 |
|---|---|---|---|---|---|---|
| **X-VLA**（cotrain） | `2toINF/X-VLA-RoboTwin2` | 100% | 67.96% / 20.95% | 全量 66.56%（50 task × 100 ep，3328/5000）<br>日常 93.2%（5 task × 50 ep，233/250）<br>click_bell 96%（48/50） | 全量 **−1.40pp**<br>日常 **+1.2pp**<br>click_bell −4pp | ✅ 同 ckpt、同 task；全量与官方同为 100 次/task；机器不同（V100 fp32 vs 官方 bf16） |
| **ACT**（sft） | `Avada11/RoboTwin-Model-AgileX-ACT` | 58% | 29.74% / 1.74% | click_bell 92%（46/50，100-demo ckpt） | +34pp | ❌ 公开 ckpt 是 100-demo，官方 50-demo；只能作参考 |
| **DP**（sft） | `Avada11/RoboTwin-Model-AgileX-DP` | 54% | 28.04% / 0.64% | click_bell 80%（40/50，100-demo ckpt） | +26pp | ❌ 同上 |
| **DB-CogACT** | `Dexmal/robotwin-db-cogact/<task>` | 不在榜单 | 不在榜单 | 4 个 task 有效平均 56.8% | 平均 **−1.8pp** | ⚠️ 4 个 task；官方值来自 Dexbotic 论文/repo，不是榜单快照 |
| **π0** | `nextbig/pi0-robotwin-30fps-tasks5` | 无官方 RoboTwin ckpt | — | 未跑 | — | ❌ 训练 task / 控制频率未披露，不可比 |

> 日常 5 task 的官方均值 **92.0%** = 这 5 个 task 的官方 Easy 值平均
> （100 / 99 / 84 / 100 / 77），不是榜单的 50-task 均值；算法见第三节。

### DB-CogACT 逐 task

| task | 我们 | 官方 | 差 | n |
|---|---|---|---|---|
| grab_roller | **92%**（46/50） | 89% | +3pp | 50 |
| adjust_bottle | **100%**（35/35 有效） | 99% | +1pp | 35（15 个坏种剔除） |
| place_phone_stand | **16%**（8/50） | 18% | −2pp | 50 |
| place_empty_cup | **19%**（19/100） | 28% | −9pp | 100 |
| **有效平均** | **56.8%** | **58.5%** | **−1.8pp** | — |

> 官方值出处：Dexbotic 论文/官方 repo（DB-CogACT 不在 RoboTwin 榜单快照里）。
> `place_empty_cup` 是 V100 fp16 vs 官方 H100 bf16，9pp 差里含精度因素，标“待定”而不是“我们错了”。

---

## 三、怎么用（伙伴三步）

1. 伙伴在**我们的平台**跑，协议固定：同 task 集、同集数、同种子、同镜像。
2. 和**我们同栈复现的官方 ckpt** 比：`Δ_同栈 = 伙伴 − 我们复现`。
3. 换算到官方：`Δ_官方 ≈ Δ_同栈 + (我们复现 − 官方)`。

第 2 项是校准偏移，不是伙伴的误差；两项相加只能给区间，不能给精确值。

以日常 5 task 考场为例：我们同栈跑的官方 X-VLA（5 task × 50 ep）是 93.2%，
官方同 5 task 均值是 92.0%（100 trials/task），校准偏移 +1.2pp。
**准入判定直接用 93.2% 作参照**：`Δ = X − 93.2`；+1.2pp 是校准偏移，且在噪声内，按 0 处理。
对外汇报才用 `X − 92.0` 作近似，不用它判达标。（X 是伙伴实测值，不是示例数。）

---

## 四、已知差异（为什么不能直接比）

| 维度 | 官方 | 我们 | 影响 |
|---|---|---|---|
| 机器 / 精度 | 官方 bf16（A100/H100 视作者） | V100-32GB fp32（V100 无 bf16） | 已用 X-VLA 全量校准到 −1.40pp |
| 评测集数 | 100 trials/task | 校准全量 100；日常 5 task 50 | 50 vs 100 有采样噪声；单 task n=50 约 ±5–11pp |
| 训练数据 | 50 demo_clean × 50 task | X-VLA 用作者 ckpt；ACT/DP 公开权重是 100-demo | ACT/DP 只能作 100-demo 参考，不算同口径 |
| task 覆盖 | 50 task | 校准全量 50；日常考场 5 | 5 task 分数不能直接对 50-task 均值 |
| 接口 / 栈 | XPolicyLab | 本仓镜像 / 适配器 | 适配器差异计入校准偏移 |
| 榜单版本 | 2026-11-20 快照 | 同左 | 换快照要重跑校准，不能跨版本比 |

---

## 五、待补

| 项 | 状态 | 下一步 |
|---|---|---|
| X-VLA 50 task × 50 ep | 未跑（现有 66.56% 是 100 ep/task） | 若要和伙伴的 50 ep 直接对全量，补这一轮 |
| ACT / DP 50-demo 权重 | 公开仓没有 | 找 50-demo 权重，或自训（属 R01） |
| DB-CogACT 第 5 个 task | 无公开头 | 等作者发布，或明确标“不覆盖” |
| π0 官方 ckpt / 口径 | 未披露 | 暂不进榜 |
| Hard 全量 | 官方仅 X-VLA 有 20.95%；我们的 Hard 复现待补 | 补齐其余模型与我们的复现 |

---

## 相关

- 官方快照说明：`docs/data/official/README.md`
- 校准表（逐条证据）：`docs/decks/calibration-2026-11-25.md`
- 基模榜单（我们已跑出的数）：`docs/tutorial/leaderboard.md`
- 对照行生成器：`scripts/ci/calibration_row.py`
