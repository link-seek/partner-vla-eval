---
title: 伙伴 01：配准交付
parent: 评测教程
nav_order: 3
---

# 伙伴 01：认模型，对号入座，配准交付

> 目标：把你训好的模型改成 harness 能直接跑的 serve yaml（不教训模型，只教交模型）。
> 时间：30 分钟 ｜ 前置：读完 `quickstart`。
> 你将得到：改好的 serve yaml（没有官方支持时先给草稿）+ 交接信息（权重版本等 yaml 里没有的）。

本教程用 RobotWin 做示例，不是只接 RobotWin。官方支持的模型族不少（各榜配置见族目录），但带 RobotWin 配置的只有两份；照着改★即可，其余字段不动。自己的模型还没有官方支持的，**也先把 yaml 写出来**（那时它是"草稿"：填模型路径、chunk、相机、动作维度这些信息类字段，`extends`/`script` 照官方族目录的样子占位），连同需求一起发；适配脚本由我们补，补完它才变成可跑配置。详见下面「没有官方支持怎么办」。

与上游的关系：上游 [CONTRIBUTING 六步](https://github.com/allenai/vla-evaluation-harness/blob/main/CONTRIBUTING.md#adding-a-model-server)里，伙伴只涉及第 5 步（`configs/model_servers/<name>/`）；第 1–4 步是实现，官方支持已覆盖；第 6 步由 smoke 代验。卡住时可按节号去上游问。

不用克隆仓库：下面两例 yaml 就是上游原文，照抄改★即可；对接表单在最后一节直接链接。

## 官方支持哪些

| 模型族 | 官方支持 | 本教程（RobotWin）怎么走 |
|---|---|---|
| DB-CogACT（Dexbotic） | 有：LIBERO / CALVIN / Simpler / RoboTwin / ManiSkill2 | **B**：抄 `db_cogact/robotwin2.yaml`，改★ |
| X-VLA | 有：LIBERO / CALVIN / Simpler / VLABench / RoboTwin | **C**：抄 `xvla/robotwin.yaml`，改★；RobotWin 支持由 xieyucheng 提供 |
| LeRobot 系（π0/π0.5/GR00T/SmolVLA…） | 有：10 份配置，LIBERO/base 口径 | 没有 RobotWin 配置，要报 RobotWin 提需求 |
| CogACT（Microsoft 原版，7-DoF） | 有：RT-1/Bridge | 没有 RobotWin 配置，要报 RobotWin 提需求 |
| 其他（OpenVLA / OFT / Pi0…） | 有对应 server，配置见该族目录 | RobotWin 无配置的提需求 |
| 以上都不是 | 无 | 先交 yaml 草稿 + 需求给 xieyucheng（模型、权重、目标榜）；我们补适配后再回来确认★ |

官方支持 ≠ 有 RobotWin 配置：族目录里有 yaml，只代表那个榜能用。RobotWin 目前只有上面两份。

## 怎么改：B / C 两例

### B：DB-CogACT

官方 [`db_cogact/_base.yaml`](https://github.com/allenai/vla-evaluation-harness/blob/main/configs/model_servers/db_cogact/_base.yaml)（不动）+ [`robotwin2.yaml`](https://github.com/allenai/vla-evaluation-harness/blob/main/configs/model_servers/db_cogact/robotwin2.yaml)（改★）：

```yaml
# _base.yaml（不动）
script: "src/vla_eval/model_servers/dexbotic/cogact.py"
args:
  port: 8000
  use_text_template: true
```

```yaml
# robotwin2.yaml（改★）
extends: _base.yaml
args:
  model_path: Dexmal/robotwin-db-cogact/adjust_bottle  # ★按 task 分头逐个列
  chunk_size: 16                                        # ★照抄对应榜文件
  camera_keys: '["head_camera", "left_camera", "right_camera"]'  # ★照抄
  use_text_template: false                              # robotwin2 覆写，照抄
```

### C：X-VLA

官方 [`xvla/_base.yaml`](https://github.com/allenai/vla-evaluation-harness/blob/main/configs/model_servers/xvla/_base.yaml)（不动）+ [`robotwin.yaml`](https://github.com/allenai/vla-evaluation-harness/blob/main/configs/model_servers/xvla/robotwin.yaml)（改★）：

```yaml
# _base.yaml（不动）
script: "src/vla_eval/model_servers/xvla.py"
args:
  denoising_steps: 10
  port: 8000
```

```yaml
# robotwin.yaml（改★）
extends: _base.yaml
args:
  model_path: "2toINF/X-VLA-RoboTwin2"  # ★照抄对应榜文件
  benchmark_profile: "robotwin"         # ★照抄
  domain_id: 6                          # ★官方 recipe
  chunk_size: 30                        # ★官方值（不是 16，别按 CogACT 脑补）
```

**填★注意**：

| 项 | 怎么填 |
|---|---|
| `model_path` | 按 task 分头的逐个列齐；缺头的 task 排不上 |
| `chunk_size` | 照对应族：B 是 16，C 是 30，别互相套 |
| `script` / `extends` | 不动 |
| `fast_init` | benchmark 侧参数（`action_type: ee` 时自动关），不在 serve yaml 里 |
| dtype | 不是 yaml 字段，也不用你填：我们按卡型定——V100 上 X-VLA 用 fp32、DB-CogACT 用 fp16；换卡另定 |

### 常见歧义（2026-11-25 独立读者实测）

下面 7 条是"没看过本仓的人"按本教程走一遍时真实卡住的地方，直接给答案：

| 问题 | 答案 |
|---|---|
| `model_path` 写一个还是多个？ | 看权重形态：**单仓共享**（X-VLA）写一个 repo，全 task 共用；**按 task 分目录**（DB-CogACT）逐个列，缺头的 task 不跑。表里"按 task 分头逐个列"只适用于后者 |
| 权重版本怎么钉？ | serve yaml **没有** revision 字段。伙伴权重以 **OBS 前缀 + manifest + sha256** 为准（表单里填）；公开基线才用 Hub commit 溯源（示例：X-VLA `a157c58…`、DB-CogACT `4c6404…`）。不要写成 `repo@sha`，解析不了 |
| 动作维度/rot6d 不知道怎么办？ | 填**原生产出**；不确定就写"不确定"，不要猜。spec 由 benchmark 定，smoke 会暴露不匹配。先例：X-VLA 原生 20D EE（rot6d），考场要 16D（quat），差异在 `-ee16` 变体镜像里转换 |
| C 例为什么没有 `camera_keys`？ | 相机与状态由 benchmark 下发；`camera_keys` 是 CogACT server 自己的参数，只有需要它的族才填 |
| `send_state` 是关节角还是 EE？ | benchmark 决定。RobotWin2 下发 **14 维关节角**；EE 模型由适配层转换，伙伴不用在 yaml 里声明 |
| RobotWin 全量 task 清单在哪？ | [官方榜单](https://robotwin-platform.github.io/leaderboard)列了 50 个；本考场 5 个 task 见 `configs/registry/model-registry.json` 的 `exam.tasks` |
| yaml 放哪、要不要交 `_base.yaml`？ | 伙伴**不落地文件**：yaml 发给我们，放入 `configs/model_servers/<family>/<benchmark>.yaml`，不覆盖上游；`_base.yaml` 不用交、不用改 |

## 交给我们

yaml 已经写了的（相机、chunk、profile、domain_id）不用再填表，只补它写不了的：

| 要交的 | 怎么准备 |
|---|---|
| serve yaml | 按 B / C 模板改好★ |
| 权重版本 | **OBS 前缀 + manifest**（每个 task 的子前缀 + 文件名 + sha256）；按 task 分头的逐个列。临时凭证由我们发，限前缀/限期 |
| 自测分数（可选） | 你们跑过的分数 + 配置（task/集数/seed），只作对照锚点 |

权重只从 OBS 收；HF 只用于公开基线（境内镜像加速），不作为伙伴权重通道。

新族／官方没有的模型：另填 [对接表单](https://github.com/link-seek/partner-vla-eval/blob/main/docs/partner-onboarding.md)，字段全一些，不知道的空着。

流程：

| 阶段 | 谁做 | 产出 |
|---|---|---|
| 本地验（可选） | 你 | 有 GPU 且装了上游 harness：`vla-eval test -c <你的serve.yaml>`；没有就跳过 |
| 对接 | 你 → xieyucheng | 标题 `【评测对接】<模型名>`，发 yaml + 交接信息 |
| smoke | 我们 | 1 task×1ep（B `grab_roller` / C `adjust_bottle`），1 天内回 spec 对齐摘要；不过按下面三种打回 |
| 全量 | 我们 | 进 [02-full-and-report.md](https://github.com/link-seek/partner-vla-eval/blob/main/docs/tutorial/partner/02-full-and-report.md) |

smoke 不过的三种情况：

| 现象 | 根因 | 下一步 |
|---|---|---|
| serve 起不来（403 / 404 / 路径三段式） | OBS 前缀不对、凭证过期，或没按 manifest 传全 | 核对前缀与凭证有效期，补传 manifest 后重跑 |
| 跑满但全 0 分、零异常 | 口径错（EE 当关节喂等） | 按模板改 serve yaml，重交 |
| 全 ERROR 但 exit 0 | error 当数据 | 先看 errors 列；infra / 坏种子单列重跑 |

**评测从哪一步开始**：从"可跑的 yaml"开始——smoke 通过 → 全量。模型不在官方支持列表时，你交的 yaml 先算草稿，我们补完适配（第 1–4 步）把它变成可跑配置，再进 smoke。

## 没有官方支持怎么办（草稿 yaml）

yaml 只是配置壳：真正跑起来靠它 `extends` 的 `_base.yaml` 里那句 `script` 指向的适配脚本。所以：

| 上游状态 | 你的 yaml 是 | 能不能直接开跑 |
|---|---|---|
| 有该族 server 脚本、有本考场配置 | 可跑配置（改★） | 能 |
| 有 server 脚本、缺考场配置 | 可跑配置（补 profile/domain_id/chunk） | 能 |
| 连 server 脚本都没有 | **草稿**（需求规格） | 不能，等我们补适配 |

草稿 yaml 要写对信息类字段，它们是我们写适配的输入：

- `model_path`：OBS 子前缀（按 task 分头的逐个列，和表单一致；预热由我们做）
- `chunk_size`：一次出几个动作
- `camera_keys`：照实写相机名（名字对不上会黑图）
- 动作维度/含义（qpos / EE / rot6d / quat）：表单里填，yaml 里不体现，但必须说清

`extends` / `script` 照官方族目录的样子先写上占位，别自称已经跑通——smoke 会验。适配补完后我们会回填并把 yaml 变成正式配置，再和你确认★字段。

## 提交前自检

- [ ] 权重可拉：OBS 前缀 + manifest + sha256 已填，临时凭证未过期；按 task 分头的列齐。
- [ ] 按 task 分头的都列齐了；缺头的 task 不跑。
- [ ] yaml 只改了★：`script` / `extends` 没动，B 的 `chunk_size` 是 16、C 是 30。
- [ ] 有 GPU 的话本地 `vla-eval test -c` 过了；没有就注明“无 GPU，等 smoke 代验”。
- [ ] 发给 xieyucheng，标题 `【评测对接】<模型名>`，附 yaml + 交接信息。
