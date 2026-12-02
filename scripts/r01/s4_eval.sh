#!/usr/bin/env bash
# R01 S4 评测编排：5 task ×（clean_50 / b550）× 2 难度（demo_clean=Easy / demo_randomized=Hard）× N 集
# 在 0002 上跑（GPU1 评测卡）。约束：
#   - 只对「训练完成」的 ckpt 跑（读 ckpt 内 epoch，epoch+1 >= 期望 epoch）
#   - 已有 aggregate 的组合跳过（可反复续跑，不重复烧卡）
#   - 每个组合用独立 workdir，aggregate 落在 <workdir>/results/dp/<task>_aggregate.json
# 用法：
#   bash scripts/r01/s4_eval.sh --dry-plan                 # 只打印计划（不跑），用于就绪核对
#   bash scripts/r01/s4_eval.sh --episodes 50 --gpu 1       # 真跑（串行）
#   bash scripts/r01/s4_eval.sh --tasks "grab_roller ..."    # 覆盖 task 清单（host 无 bench_config 时）
set -uo pipefail

GPU=1; EPISODES=50; DRY=0; TASKS=""
CKPT_ROOT=/root/r01/r01-ckpt
SMOKE=/root/r01/smoke_serve.sh
S4_ROOT=/root/r01/smoke_s4
IMAGE=vla-serve-robotwin-dp:0.8.2-dev
PORT=8030
STEPS=40000
HERE="$(cd "$(dirname "$0")" && pwd)"

while [ $# -gt 0 ]; do
  case "$1" in
    --gpu) GPU="$2"; shift 2 ;;
    --episodes) EPISODES="$2"; shift 2 ;;
    --tasks) TASKS="$2"; shift 2 ;;
    --port) PORT="$2"; shift 2 ;;
    --dry-plan) DRY=1; shift ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

[ -n "$TASKS" ] || TASKS="$(python3 "$HERE/../data/bench_config.py" tasks)"

expected(){ local N="$1" B; B=$(( (N * 58 + 99) / 100 )); [ "$B" -gt 0 ] || B=1; echo $(( (STEPS + B - 1) / B )); }

# 读 ckpt 内 epoch（容器路径 /root/r01/r01-ckpt/xxx -> /ckpt/xxx）
ckpt_epoch(){
  local cont="/ckpt/${1#/root/r01/r01-ckpt/}"
  docker run --rm -v /root/r01:/src:ro -v /root/r01/r01-ckpt:/ckpt:ro --entrypoint bash vla-robotwin-train-dp:dev \
    -lc "conda run -n robotwin python /src/probe_pickle3.py $cont" 2>/dev/null \
    | sed -n 's/.*epoch=\([0-9][0-9]*\).*/\1/p' | head -1
}

PLAN=0
for t in $TASKS; do
  for r in clean_50 b550; do
    case "$r" in clean_50) N=50 ;; b550) N=550 ;; esac
    EXP=$(expected "$N"); CK="$CKPT_ROOT/serve/$t-$r-$N-0/$N.ckpt"
    if [ ! -f "$CK" ]; then echo "SKIP  $t/$r (ckpt missing)"; continue; fi
    EP=$(ckpt_epoch "$CK"); EP=${EP:-0}
    if [ "$EP" -lt $((EXP - 1)) ]; then echo "WAIT  $t/$r (epoch $EP/$EXP 未训完)"; continue; fi
    for cfg in demo_clean demo_randomized; do
      WD="$S4_ROOT/$t-$r-$cfg"; AGG="$WD/results/dp/${t}_aggregate.json"
      if [ -f "$AGG" ]; then echo "DONE  $t/$r/$cfg (aggregate 已存在，跳过)"; continue; fi
      if [ "$DRY" = "1" ]; then echo "PLAN  $t/$r/$cfg -> $WD ($EPISODES ep, GPU$GPU, port $PORT)"; PLAN=$((PLAN+1)); continue; fi
      echo "RUN   $t/$r/$cfg ($EPISODES ep)"
      bash "$SMOKE" --image "$IMAGE" --policy dp --ckpt-host "$CK" --task "$t" \
        --task-config "$cfg" --ckpt-layout serve --skip-expert false \
        --episodes "$EPISODES" --gpu "$GPU" --port "$PORT" --workdir "$WD" \
        || echo "FAIL  $t/$r/$cfg (see $WD/run.log)"
    done
  done
done
[ "$DRY" = "1" ] && echo "PLAN total runs=$PLAN"
exit 0
