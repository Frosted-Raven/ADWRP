import argparse
import sys

from simlib import CURRENT, KEYS, add_scenario_args, grid, header, legend, scenarios, sweep


def main():
    ap = argparse.ArgumentParser(description="Run the current loop coefficients across every scenario and report pass/fail")
    ap.add_argument("--stage", choices=["both", "helper", "main"], default="both")
    ap.add_argument("--workdir", default="build/fast")
    add_scenario_args(ap)
    args = ap.parse_args()

    header(args, f"SyncE range test on {args.workdir}")
    stages = ["helper", "main"] if args.stage == "both" else [args.stage]
    failed = {}
    for stage in stages:
        cand = CURRENT[stage]
        fixed = {} if stage == "helper" else dict(zip(KEYS["helper"], CURRENT["helper"]))
        print(f"\n== {stage} loop")
        table, out = sweep(args.workdir, stage, [cand], scenarios(args, stage), fixed, args, stage, "range")
        passes, total = grid(cand, table[cand], stage, args, "current")
        legend(stage)
        print(f"  all runs: {out}")
        failed[stage] = total - passes

    total_failed = sum(failed.values())
    summary = ", ".join(f"{stage} {n} failed" for stage, n in failed.items())
    print(f"\n{'PASS' if total_failed == 0 else 'FAIL'}: {summary}")
    sys.exit(1 if total_failed else 0)


if __name__ == "__main__":
    main()
