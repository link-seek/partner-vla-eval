#!/usr/bin/env python3
"""R01 S4 结果汇总：把 s4_eval.sh 产出的逐组合 aggregate JSON 汇成一张 markdown 表。

用法：
  python3 scripts/r01/s4_rollup.py --root /root/r01/smoke_s4
  python3 scripts/r01/s4_rollup.py --root /root/r01/smoke_s4 --out docs/data/r01_s4_table.md

目录约定（由 s4_eval.sh 生成）：<root>/<policy>-<task>-<regime>-<cfg>/results/<policy>/<task>_aggregate.json
  policy ∈ {act,dp}；task 含下划线；regime ∈ {clean_50,b550}；cfg ∈ {demo_clean,demo_randomized}
  例：act-grab_roller-clean_50-demo_clean
因为 task/regime/cfg 都只用下划线（无连字符），按 '-' split 恰好得到 4 段。
"""
import argparse
import glob
import json
import os
import sys


def parse_meta(dirname: str):
    parts = dirname.split("-")
    if len(parts) != 4:
        return None
    policy, task, regime, cfg = parts
    if policy not in ("act", "dp") or regime not in ("clean_50", "b550"):
        return None
    if cfg not in ("demo_clean", "demo_randomized"):
        return None
    return policy, task, regime, cfg


def read_agg(path: str):
    d = json.load(open(path))
    t = d.get("tasks", [d])[0]
    eps = t.get("episodes", [])
    seeds = [e.get("seed") for e in eps]
    ok = sum(1 for e in eps if (e.get("metrics") or {}).get("success"))
    err = int(t.get("num_errors") or 0) or sum(
        1 for e in eps if e.get("failure_reason") or e.get("failure_detail"))
    return ok, len(eps), len(set(seeds)), err


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default="/root/r01/smoke_s4")
    ap.add_argument("--out", default=None)
    args = ap.parse_args()

    rows = []
    for agg in glob.glob(os.path.join(args.root, "*", "results", "*", "*_aggregate.json")):
        dirname = os.path.basename(os.path.dirname(os.path.dirname(os.path.dirname(agg))))
        meta = parse_meta(dirname)
        if not meta:
            continue
        policy, task, regime, cfg = meta
        ok, n, uniq, err = read_agg(agg)
        rows.append((policy, task, regime, cfg, ok, n, uniq, err, agg))

    rows.sort(key=lambda r: (r[0], r[1], r[2], r[3]))
    lines = []
    lines.append(f"# R01 S4 汇总（root={args.root}）\n")
    lines.append(f"组合数：{len(rows)}\n")
    lines.append("| policy | task | regime | 难度 | 成功 | 成功率 | 不同种子 | num_errors |")
    lines.append("|---|---|---|---|---|---|---|---|")
    for policy, task, regime, cfg, ok, n, uniq, err, _ in rows:
        diff = "Easy" if cfg == "demo_clean" else "Hard"
        rate = f"{(100.0 * ok / n):.1f}%" if n else "-"
        flag = "" if err == 0 else " ⚠️"
        lines.append(f"| {policy} | {task} | {regime} | {diff} | {ok}/{n} | {rate} | {uniq} | {err}{flag} |")
    out = "\n".join(lines) + "\n"
    if args.out:
        os.makedirs(os.path.dirname(args.out), exist_ok=True)
        open(args.out, "w").write(out)
        print(f"[rollup] wrote {args.out} ({len(rows)} rows)")
    else:
        sys.stdout.write(out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
