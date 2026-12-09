---
title: R01 S3 进度（长分支）
nav_exclude: true
status: living
---

# R01 S3 进度

> 工作方式（2026-11-28 起）：S3/S4 期间的脚本、文档、deck 修改**全部累积在长分支** `ops/r01-s3-2026-11`，
> 不再每个小修开一个 PR。等 ACT/DP 训练与验证到一个里程碑，再一次性开 PR 合并。
> 例外：必须立即生效的 workflow / payload 修复，仍单独合并（它们无法只在分支生效）。

---

## 计划

| 项 | 内容 |
|---|---|
| ACT | 5 task ×（clean_50 / randomized_500）= 10 ckpt，每个 40k 步 |
| DP | 同 10 个；入口已就绪（`scripts/r01/s3_train_dp.sh`，1 epoch 干跑通过） |
| 训练入口 | `scripts/r01/s3_train_act.sh` / `s3_train_dp.sh`（自动换算 epochs、`--ipc=host`、产物校验） |
| 评测入口 | `smoke_serve.sh` 新增 `--task-config`（Easy/Hard）与 `--ckpt-layout serve`（DP 训练产物） |
| 链条 | `scripts/r01/s3_act_chain.sh` / `s3_dp_chain.sh`（顺序跑、已有 ckpt 跳过、失败即停） |
| 镜像 | `vla-robotwin-train:dev`（einops + dm_control） |
| 数据 | `/data/robotwin-train`（5 task，A=50 / B=550） |
| 产物 | `/root/r01/r01-ckpt/<task>-<regime>-s0/policy_last.ckpt` |

## 进度

| task / regime | 状态 | 备注 |
|---|---|---|
| grab_roller / clean_50 | ✅ | 3h35m；GPU1 1 集 smoke **1/1 success** |
| grab_roller / randomized_500 | ✅ | 3h10m；Hard 1 集 smoke **1/1 success** |
| adjust_bottle / clean_50 | ✅ | 3h38m；Easy 1 集 smoke **1/1**（bundled seeds） |
| adjust_bottle / randomized_500 | ✅ | 3h30m；Hard 1 集 smoke **1/1** |
| place_phone_stand / clean_50 | ✅ | 3h38m；Easy 1 集 0/1（num_errors=0，链路正常） |
| place_phone_stand / randomized_500 | ✅ | 3h31m；Hard 1 集 0/1（num_errors=0） |
| click_bell / clean_50 | ✅ | 3h40m；Easy 1 集 smoke **1/1** |
| click_bell / randomized_500 | ✅ | 3h19m；Hard 1 集 smoke **1/1** |
| handover_block / clean_50 | ✅ | 3h39m；Easy 1 集 0/1（num_errors=0） |
| handover_block / randomized_500 | ✅ | 3h47m；Hard 1 集 0/1（num_errors=0） |

## DP 入口（2026-11-28 干跑）

`bash scripts/r01/s3_train_dp.sh --task grab_roller --regime clean_50 --gpu 1 --epochs 1 --dry-run`

- 36 batch/epoch（batch=128, N=50）→ 40k 步约 1112 epoch，预计 **~7.4h/ckpt**
- ckpt 落点修正：`save_checkpoint` 的路径相对 CWD（`policy/DP/checkpoints/`），不在 hydra.run.dir；
  脚本会取出并复制成 serve 期望的 `serve/<task>-<clean_50>-50-0/50.ckpt`
- 干跑产出：`50.ckpt` **1.5G** + `run.json`
- serve 加载验证（GPU1，1 集）：**num_errors=0**（1 epoch 未训练，success 0/1 属预期）
- serve 加载验证（GPU1，1 集）：**num_errors=0**（1 epoch 未训练，success 0/1 属预期）

## 实测吞吐

- 40k 步（5715 epoch，clean_50）≈ **3h35m**
- 10 个 ckpt 预计 **36–45 小时**（ACT）
- 总周期（含 S4）预计 **4–6 天**，预算约 **¥3500–5000**

## 怎么查

```bash
ssh root@114.116.228.0 'tail -5 /root/r01/r01-ckpt/logs/chain.log'
ssh root@114.116.228.0 'for d in /root/r01/r01-ckpt/*-s0; do
  [ -f "$d/policy_last.ckpt" ] && echo "DONE $(basename $d)"; done'
```

## S4 准备

- **编排脚本已就绪**：`scripts/r01/s4_eval.sh`（就绪门控 + 可续跑，覆盖 **ACT+DP 共 20 ckpt**）。
  `--dry-plan` 实测（2026-12-02T02:1xZ）：ACT 10 个 ckpt 全就绪 → 20 组（×demo_clean/demo_randomized）；
  DP 2 个真 ckpt → 4 组；`grab_roller/b550` 判 `WAIT 0/126`，其余 5 个 DP ckpt 判 `SKIP missing`；合计 PLAN=24（DP 齐后应为 40）。
  DP 齐后 `bash scripts/r01/s4_eval.sh --episodes 50 --gpu 1`；ACT 那 20 组可提前并行跑（`--policy act`）。

### S4 执行（2026-12-02 起）

- **ACT pilot**（grab_roller clean_50 Easy，1 集）：`1/1 success, num_errors=0 → PASS`
  → ACT serve 镜像 `vla-serve-robotwin-act:0.8.2-dev` 验证通过（aggregate `/root/r01/smoke_actpilot/results/act/grab_roller_aggregate.json`）。
- **已并行启动 ACT 半区 S4**：`s4_eval.sh --policy act --episodes 50 --gpu 1`（GPU1；20 组顺序、可续跑；
  日志 `/root/r01/r01-ckpt/logs/s4_act.log`；每个组合 aggregate 落 `smoke_s4/act-<task>-<regime>-<cfg>/results/act/`）。
- **DP 半区**：待 DP ckpt 训练完成后用同一脚本（`--policy dp`）在 GPU1 补齐。
- **汇总脚本**：`scripts/r01/s4_rollup.py` 把全部 aggregate 汇成一张 markdown 表（policy/task/regime/难度/成功率/种子数/num_errors）；
  已用 ACT pilot 的 aggregate 验证解析正确（act grab_roller clean_50 Easy 1/1 100% 1 0）。S4 跑完 `--root /root/r01/smoke_s4` 即出总表归档。
- **2026-12-03 复核（ACT grab_roller/b550 异常）**：Easy 组 `num_errors=30`、Hard `0/50`。
  - traceback：`_base_task.py setup_scene -> sapien.SapienRenderer() -> RuntimeError: Failed to find a supported physical device "cuda:0"` —— 一层是**评测 GPU 瞬态占用**。
  - 但更深层：`master_b2.log` 记录 `DONE ACT grab_roller/b550` @ **2026-11-30 22:32Z**（真训完，3h24m），
    而 `grab_roller-b550-s0/policy_last.ckpt` 的 mtime 是 **2026-12-02 09:05**（被我 12-02 的失败干跑覆盖），
    且评测中非错误集也 0 成功（同 task clean_50=84%）→ **该 ckpt 已被覆盖成 1-epoch 垃圾，需重训**。
    仅此一个 ACT b550 ckpt 受影响（其余 mtime 均在 12-01 及更早，未被动）。
  - 处置：删除这两个坏 aggregate；`s4_eval.sh` 现把「旧 aggregate 有 num_errors」判为未完成、删后重跑，组间 `sleep 8`。
    **ACT grab_roller/b550 需先重训**（约 3.4h）再重测，否则补齐也仍是 0%。
  - 2026-12-04 补：守护脚本再加一步——重训完成后**先删第一遍在坏 ckpt 上跑出的 grab_roller/b550 垃圾 aggregate 再补测**
    （否则 `num_errors=0` 的 0/50 会被误判 DONE 跳过，垃圾进总表）。守护已用修复版重启。
- 资源：GPU0 = DP 训练，GPU1 = ACT S4 评测（并行）。若 DP ckpt 中途完成需做 1 集 smoke，临时暂停 S4、跑完再续（脚本可续跑，已跑组合不重复）。

### S4 ACT 半区中间结果（2026-12-04T01:1xZ，8/20 组）

`python3 /root/r01/s4_rollup.py --root /root/r01/smoke_s4` 实测输出：

| task | regime | 难度 | 成功 | num_errors | 备注 |
|---|---|---|---|---|---|
| adjust_bottle | clean_50 | Easy | 50/50 (100%) | 0 | ✅ |
| adjust_bottle | clean_50 | Hard | 18/50 (36%) | 0 | ✅ |
| grab_roller | clean_50 | Easy | 42/50 (84%) | 0 | ✅ |
| grab_roller | clean_50 | Hard | 17/50 (34%) | 0 | ✅ |
| adjust_bottle | b550 | Easy | 20/50 (40%) | **30 ⚠️** | 瞬态 `sapien EnvStartError: cuda:0`，待守护第二遍 REDO |
| adjust_bottle | b550 | Hard | 49/50 (98%) | 0 | ✅ |
| place_phone_stand | clean_50 | Easy | 3/50 (6%) | 0 | ✅（低成功率是任务本身难，链路正常） |
| place_phone_stand | clean_50 | Hard | 0/50 (0%) | **22 ⚠️** | 瞬态 `sapien EnvStartError: cuda:0`，待守护第二遍 REDO |

当前跑 `act-place_phone_stand-b550-demo_clean`（[38/50] 进行中）。抓到的规律：
`num_errors≠0` 的组错误类型全是同一瞬态 `sapien EnvStartError: Failed to find a supported physical device "cuda:0"`
（与 grab_roller/b550 同因，非 ckpt 问题）。`s4_eval.sh`（已部署）会在守护的第二遍自动把这些组 REDO，
`sleep 8` 组间回收显存。
- `smoke_serve.sh` 已支持 `--task-config demo_clean|demo_randomized` 与 `--skip-expert false`（bundled seeds）——S4 必须用 bundled，否则会出现 `UnStableError`（seed 100000 的 bottle 不稳定，2026-11-28 实测）
- `smoke_serve.sh` 支持 `--task-config demo_clean|demo_randomized`（2026-11-28），
  每个 ckpt 可跑 Easy/Hard 两列
- 计划：20 ckpt × 2 难度 × 50 ep = 2000 集；按 ckpt 逐条跑，聚合进 R01 表

### 每个 DP ckpt 完成后的 bundled-seed 1 集 smoke 模板（GPU1）

```bash
bash /root/r01/smoke_serve.sh --image vla-serve-robotwin-dp:0.8.2-dev --policy dp \
  --ckpt-host /root/r01/r01-ckpt/serve/<task>-<clean_50|b550>-<50|550>-0/<N>.ckpt \
  --task <task> --task-config demo_clean|demo_randomized --ckpt-layout serve \
  --skip-expert false --episodes 1 --gpu 1 --port 8030 --workdir /root/r01/smoke
```
断言：`num_errors=0` 且种子不重复（脚本已内建）。

## 自动巡检（2026-12-02）

- automation `R01 DP 进度巡检`（每 2 小时）：ssh 0002 跑 `/root/r01/r01_monitor.sh`，
  仅在「链条推进 / 新 ckpt 落盘 / 链条非存活且未 ALL DONE」时发邮件到默认邮箱；
  无变化则静默，不刷屏。脚本状态键不含 GPU 百分比（避免抖动刷屏）。
- 说明：巡检只**报警/报进度**，不自动跑 smoke（避免无人值守时装错难度/端口）。
  收到「新 ckpt 完成」邮件后，按上面的模板逐个人工 smoke 并记入进度表。

## DP 进度（2026-12-02 01:47Z 校正）

口径与 ACT 对齐为 **clean_50 / b550**（b550 = 50 clean + 500 randomized = 550 集），
`randomized_500`（仅 500）不再作为 B 口径。

| ckpt | 状态 | 依据 |
|---|---|---|
| 5 × clean_50（grab/adjust/place/click/handover）| ✅ | ckpt 内 epoch=1379（完成 1380/1380）|
| 5 × b550（grab/adjust/place/click/handover）| ✅ | ckpt 内 epoch=125（完成 126/126）|

**DP 10/10 于 2026-12-07T03:40:47Z `DP ALL DONE`**，全部经 ckpt 自身 epoch 复核为真。
（handover b550 因任务 episode 长约 2.2 倍，单 ckpt 耗时 ~27h；loss 0.2→0.0002 单调下降，非故障。）

### 2026-12-09 收尾（并行两卡）

- **ACT S4**：第一遍 18/20；坏 ckpt `grab_roller/b550` 正在 GPU1 重训（580 epoch）。
- **DP S4**：GPU0 起跑（`s4_eval.sh --policy dp --gpu 0 --port 8031`），20 组 × 50 ep。
- **修复 1（s4_eval.sh）**：DP 调 smoke 时漏传 `--ckpt-layout serve`，导致 DP 走 official 布局、
  `expert_data_num` 被塞成整串目录名（`Expected int, given str`）→ serve 起不来。已补 `--ckpt-layout serve`，
  实测 yaml 变成 `ckpt_setting: clean_50, expert_data_num: 50`，serve healthy。
- **修复 2（s3_train_act.sh）**：第 84 行 grep 用了双引号，嵌在 `docker -lc "..."` 里把外层字符串截断 →
  `line 84: out: command not found`（DP 脚本用单引号所以没事）。改成单引号后重训正常进入 train。

### DP 1 集 smoke（bundled seeds，GPU1）

每完成一个 DP ckpt 跑 1 集 bundled-seed smoke（`--skip-expert false`，Easy=`demo_clean`/Hard=`demo_randomized`），
断言 `num_errors=0` 且种子不重复。

| ckpt | 难度/配置 | 结果 | 证据 |
|---|---|---|---|
| adjust_bottle clean_50 | Easy / demo_clean | **1/1 success, num_errors=0**（1 个不同种子） | aggregate `/root/r01/smoke/results/dp/adjust_bottle_aggregate.json`；`smoke_adjust_clean50.log` end `PASS` |
| grab_roller clean_50 | Easy / demo_clean | **0/1 success, num_errors=0 → PASS**（1 个不同种子；单集 0 成功属 100-demo 参考 baseline 的采样噪声，链路正常） | aggregate `/root/r01/smoke_grclean/results/dp/grab_roller_aggregate.json`；`smoke_grab_clean50.log` end `PASS`（2026-12-02T02:16Z） |

### 2026-12-02 事故与修复（干跑覆盖真实产物）

- **事故**：`s3_train_dp.sh --dry-run` / `s3_train_act.sh --dry-run` 会把 1-epoch 垃圾产物直接写进**真实产物目录**
  （DP 写到 `serve/<task>-<regime>-N-0/`），把已训练好的 `grab_roller b550`（9h28m）覆盖成 epoch=0。
- **修复**：干跑改为写 `_dryrun/`（ACT 写 `-dry` 目录），且不写 `run.json`；真实路径不再受干跑影响。
  - 验证：对 `adjust_bottle clean_50` 干跑前后，真实 `serve/.../50.ckpt` 的 md5 完全一致
    （`fcaa0dd142214dbb4cec92d2a7e48c0f`），干跑产物落在 `_dryrun/serve/...`。
- **完成度判定改为读 ckpt 自身字段**：`run.json` 可能缺失/被干跑污染，链改为直接读 ckpt 的 `epoch`
  （`epoch+1 >= 期望 epoch` 才算完成）。审计实测：grab clean_50=1379、adjust clean_50=1379、grab b550=0（垃圾）。
- **重复训练防护**：`s3_dp_chain.sh` / host 链条跳过前先验 epoch，避免把 0-epoch 产物当完成。

DP 单 ckpt 实测约 **9h28m**（原估 7.4h），剩余 8 个预计约 **3–4 天**（单卡串行）。

## 里程碑 1：ACT 10/10（2026-11-29 09:17Z）

10 个 ACT ckpt 全部落盘，每个都做了 bundled-seed 1 集 smoke：

| 结果 | 数量 | ckpt |
|---|---|---|
| smoke 1/1 | 6 | grab clean/rand、adjust clean/rand、click clean/rand |
| smoke 0/1，0 error | 4 | phone clean/rand、handover clean/rand |

单 ckpt 训练时长 3h10m–3h47m；ACT 总计约 **33 小时**。
DP 链条已于 09:49Z 启动（先跑 grab_roller clean_50，已排除干跑产物）。

## 合并计划

- 里程碑 1：ACT 10 个 ckpt 完成 + 至少 3 个 serve 1 集 smoke → 开 PR
- 里程碑 2：DP 完成 + S4 评测 → 再开 PR（含最终报告）
