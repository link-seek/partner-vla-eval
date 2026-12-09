#!/usr/bin/env bash
# R01 S4 评测编排：20 ckpt =（ACT 10 + DP 10）= 5 task ×（clean_50 / b550）× 2 难度（demo_clean=Easy / demo_randomized=Hard）× N 集
# 在 0002 上跑（GPU1 评测卡）。约束：
#   - ACT：就绪=work 目录里有 policy_last.ckpt + dataset_stats.pkl（serve 契约）
#   - DP ：就绪=serve ckpt 存在且 ckpt 内 epoch+1 >= 期望 epoch（防干跑垃圾）
#   - 已有 aggregate 的组合跳过（可反复续跑，不重复烧卡）
#   - 每组合独立 workdir，aggregate 落在 <workdir>/results/<policy>/<task>_aggregate.json
# 用法：
#   bash scripts/r01/s4_eval.sh --dry-plan                       # 只打印计划（不跑）
#   bash scripts/r01/s4_eval.sh --policy act --episodes 50        # 只跑 ACT 那 20 组
#   bash scripts/r01/s4_eval.sh --episodes 50 --gpu 1             # 全文（ACT+DP 串行）
set -uo pipefail

GPU=1; EPISODES=50; DRY=0; TASKS=""; POLICY="both"
CKPT_ROOT=/root/r01/r01-ckpt
SMOKE=/root/r01/smoke_serve.sh
S4_ROOT=/root/r01/smoke_s4
IMG_ACT=vla-serve-robotwin-act:0.8.2-dev
IMG_DP=vla-serve-robotwin-dp:0.8.2-dev
PORT=8030
STEPS=40000
HERE="$(cd "$(dirname "$0")" && pwd)"

while [ $# -gt 0 ]; do
  case "$1" in
    --gpu) GPU="$2"; shift 2 ;;
    --episodes) EPISODES="$2"; shift 2 ;;
    --tasks) TASKS="$2"; shift 2 ;;
    --policy) POLICY="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --dry-plan) DRY=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done
case "$POLICY" in act|dp|both) ;; *) echo "--policy 只允许 act|dp|both" >&2; exit 2 ;; esac
[ -n "$TASKS" ] || TASKS="$(python3 "$HERE/../data/bench_config.py" tasks)"

# DP 期望 epoch（batch=128）
exp_dp(){ local N="$1" B; B=$(( (N * 58 + 99) / 100 )); [ "$B" -gt 0 ] || B=1; echo $(( (STEPS + B - 1) / B )); }
# ACT 期望 epoch（batch=8）：仅用于 run.json 交叉核对（就绪主判据还是文件存在）
exp_act(){ local N="$1" B; B=$(( (N + 7) / 8 )); [ "$B" -gt 0 ] || B=1; echo $(( (STEPS + B - 1) / B )); }

ckpt_epoch(){  # 读 DP ckpt 内 epoch
  local cont="/ckpt/${1#/root/r01/r01-ckpt/}"
  docker run --rm -v /root/r01:/src:ro -v /root/r01/r01-ckpt:/ckpt:ro --entrypoint bash vla-robotwin-train-dp:dev \
    -lc "conda run -n robotwin python /src/probe_pickle3.py $cont" 2>/dev/null \
    | sed -n 's/.*epoch=\([0-9][0-9]*\).*/\1/p' | head -1
}

PLAN=0
run_one(){ # $1=policy $2=image $3=ckpt-host $4=task $5=cfg $6=workdir
  local pol="$1" img="$2" ck="$3" t="$4" cfg="$5" wd="$6"
  local agg="$wd/results/$pol/${t}_aggregate.json"
  if [ -f "$agg" ]; then
    local err
    err=$(python3 -c "import json;d=json.load(open('$agg'));t=d.get('tasks',[d])[0];print(int(t.get('num_errors') or 0))" 2>/dev/null || echo 999)
    if [ "$err" = "0" ]; then echo "DONE  $pol $t/$cfg"; return 0; fi
    # 旧结果带 num_errors（如 sapien 找不到 cuda 设备的瞬态失败）→ 不认，删后重跑
    echo "REDO  $pol $t/$cfg (旧结果 num_errors=$err，删除重跑)"
    [ "$DRY" = "1" ] || rm -rf "$wd/results"
  fi
  if [ "$DRY" = "1" ]; then echo "PLAN  $pol $t -> $wd ($EPISODES ep, GPU$GPU)"; PLAN=$((PLAN+1)); return 0; fi
  echo "RUN   $pol $t/$cfg ($EPISODES ep)"
  bash "$SMOKE" --image "$img" --policy "$pol" --ckpt-host "$ck" --task "$t" \
    --task-config "$cfg" --ckpt-layout serve --skip-expert false --episodes "$EPISODES" --gpu "$GPU" \
    --port "$PORT" --workdir "$wd" || echo "FAIL  $pol $t/$cfg (see $wd/run.log)"
  sleep 8  # 组间等一下，避免上一组显存没回收导致下一组 sapien 找不到 cuda 设备
}

run_act(){
  for t in $TASKS; do
    for r in clean_50 b550; do
      local D="$CKPT_ROOT/$t-$r-s0"
      if [ ! -f "$D/policy_last.ckpt" ] || [ ! -f "$D/dataset_stats.pkl" ]; then
        echo "SKIP  act $t/$r (缺 policy_last.ckpt/dataset_stats.pkl)"; continue
      fi
      for cfg in demo_clean demo_randomized; do
        run_one act "$IMG_ACT" "$D" "$t" "$cfg" "$S4_ROOT/act-$t-$r-$cfg"
      done
    done
  done
}

run_dp(){
  for t in $TASKS; do
    for r in clean_50 b550; do
      local N EXP CK EP
      case "$r" in clean_50) N=50 ;; b550) N=550 ;; esac
      EXP=$(exp_dp "$N"); CK="$CKPT_ROOT/serve/$t-$r-$N-0/$N.ckpt"
      if [ ! -f "$CK" ]; then echo "SKIP  dp $t/$r (ckpt missing)"; continue; fi
      EP=$(ckpt_epoch "$CK"); EP=${EP:-0}
      if [ "$EP" -lt $((EXP - 1)) ]; then echo "WAIT  dp $t/$r (epoch $EP/$EXP 未训完)"; continue; fi
      for cfg in demo_clean demo_randomized; do
        run_one dp "$IMG_DP" "$CK" "$t" "$cfg" "$S4_ROOT/dp-$t-$r-$cfg"
      done
    done
  done
}

[ "$POLICY" = "act" ] || [ "$POLICY" = "both" ] && run_act
[ "$POLICY" = "dp" ]  || [ "$POLICY" = "both" ] && run_dp
[ "$DRY" = "1" ] && echo "PLAN total runs=$PLAN"
exit 0
