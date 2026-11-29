import argparse
import sys

from simlib import CURRENT, KEYS, add_scenario_args, grid, header, legend, scenarios, sweep


def worst(rows):
    done = [res for _, res in rows if res is not None]
    if not done:
        return
    detect = max(r["d_detect_us"] for r in done)
    drift = max(abs(r["d_drift_ppm"]) for r in done)
    step = max(abs(r["d_step_ppm"]) for r in done)
    relock = [r["d_relock_us"] for r in done]
    relock_txt = "never" if min(relock) < 0 else f"{max(relock):.1f} us"
    print(f"  worst: holdover after {detect:.2f} us, drift {drift:.1f} ppm, step {step:.2f} ppm, relock {relock_txt}")


def main():
    ap = argparse.ArgumentParser(description="Run the current loop coefficients across every scenario and report pass/fail")
    ap.add_argument("--stage", choices=["all", "helper", "main", "holdover"], default="all")
    ap.add_argument("--workdir", default="build/fast")
    add_scenario_args(ap)
    args = ap.parse_args()

    header(args, f"SyncE range test on {args.workdir}")
    stages = ["helper", "main", "holdover"] if args.stage == "all" else [args.stage]
    if args.drop_len_us == 0 and "holdover" in stages:
        stages.remove("holdover")
    failed = {}
    for stage in stages:
        cand = CURRENT[stage]
        fixed = {} if stage == "helper" else dict(zip(KEYS["helper"], CURRENT["helper"]))
        print(f"\n== {stage} loop" if stage != "holdover" else "\n== holdover (reference dropout)")
        table, out = sweep(args.workdir, stage, [cand], scenarios(args, stage), fixed, args, stage, "range")
        passes, total = grid(cand, table[cand], stage, args, "current")
        legend(stage)
        if stage == "holdover":
            worst(table[cand])
        print(f"  all runs: {out}")
        failed[stage] = total - passes

    total_failed = sum(failed.values())
    summary = ", ".join(f"{stage} {n} failed" for stage, n in failed.items())
    print(f"\n{'PASS' if total_failed == 0 else 'FAIL'}: {summary}")
    sys.exit(1 if total_failed else 0)


if __name__ == "__main__":
    main()
