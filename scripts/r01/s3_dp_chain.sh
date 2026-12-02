#!/usr/bin/env bash
# R01 S3：DP 10 个 ckpt 顺序训练（clean_50 / b550 两个口径，失败即停）
# 2026-12-02 修订：
#   - 口径由 randomized_500 改为 b550（50 clean + 500 randomized = 550，与 ACT 一致）
#   - 跳过条件改为「ckpt 存在 且 run.json.epochs >= 期望 epoch」，避免把 1 epoch 干跑垃圾当完成
# 用法：bash scripts/r01/s3_dp_chain.sh [--gpu 0] [--data-root ...] [--ckpt-root ...]
set -euo pipefail

GPU=0
DATA_ROOT=/data/robotwin-train
CKPT_ROOT=/root/r01/r01-ckpt
STEPS=40000
while [ $# -gt 0 ]; do
  case "$1" in
    --gpu) GPU="$2"; shift 2 ;;
    --data-root) DATA_ROOT="$2"; shift 2 ;;
    --ckpt-root) CKPT_ROOT="$2"; shift 2 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

HERE="$(cd "$(dirname "$0")" && pwd)"
LOG="$CKPT_ROOT/logs/dp_chain.log"
mkdir -p "$CKPT_ROOT/logs"
say(){ echo "[$(date -u +%FT%TZ)] $*" | tee -a "$LOG"; }

# 期望 epoch：与 s3_train_dp.sh 同一公式（batch=128，50 集≈29 batch/epoch）
expected_epochs(){ # $1=N
  local N="$1" BATCHES
  BATCHES=$(( (N * 58 + 99) / 100 ))
  [ "$BATCHES" -gt 0 ] || BATCHES=1
  echo $(( (STEPS + BATCHES - 1) / BATCHES ))
}
# 已完成判定：ckpt 存在 且 run.json.epochs >= 期望
is_done(){ # $1=ckpt $2=runjson $3=expected
  [ -f "$1" ] || return 1
  [ -f "$2" ] || return 1
  local got
  got=$(python3 -c "import json,sys;print(int(json.load(open('$2')).get('epochs',0)))" 2>/dev/null || echo 0)
  [ "$got" -ge "$3" ]
}

TASKS="$(python3 "$HERE/../data/bench_config.py" tasks)"
for t in $TASKS; do
  for r in clean_50 b550; do
    case "$r" in clean_50) N=50 ;; b550) N=550 ;; esac
    EXP=$(expected_epochs "$N")
    CK="$CKPT_ROOT/serve/$t-$r-$N-0/$N.ckpt"
    RJ="$CKPT_ROOT/serve/$t-$r-$N-0/run.json"
    if is_done "$CK" "$RJ" "$EXP"; then say "SKIP DP $t/$r (verified epochs>=$EXP)"; continue; fi
    say "START DP $t/$r (expected_epochs=$EXP)"
    if ! "$HERE/s3_train_dp.sh" --task "$t" --regime "$r" --gpu "$GPU" \
         --data-root "$DATA_ROOT" --ckpt-root "$CKPT_ROOT"; then
      say "FAIL DP $t/$r"; exit 1
    fi
    say "DONE DP $t/$r"
  done
done
say "DP ALL DONE"
