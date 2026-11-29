import argparse
import csv
import itertools
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor, as_completed

KEYS = {
    "helper": ("helper_b", "helper_g", "helper_shift"),
    "main": ("b_coef", "g_coef", "g_shift"),
}


SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "src", "SyncE", "mainPll.vhd")


def defaults(path):
    text = open(path).read()
    found = dict(re.findall(r"(\w+)\s*:\s*(?:integer|natural)\s*:=\s*(-?\d+)", text))
    return {stage: tuple(int(found[k]) for k in keys) for stage, keys in KEYS.items()}


CURRENT = defaults(SOURCE)
GRID = {
    "helper": ([-60, -56, -52, -48], [32, 48, 64, 96], [4]),
    "main": ([-63, -62, -60, -56], [8, 16, 24, 32], [3]),
}
PREFIX = {"helper": "h_", "main": "m_"}


def ints(text):
    return [int(x) for x in text.split(",")]


def label(scn):
    ppm, stage = scn
    return f"{ppm:+d}ppm@{stage / 1000:g}ps"


def run(workdir, gens):
    cmd = ["ghdl", "-r", "--std=08", f"--workdir={workdir}", "tune_tb"]
    cmd += [f"-g{k}={v}" for k, v in gens.items()]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    for line in (proc.stdout + proc.stderr).splitlines():
        if "RESULT" in line:
            fields = line.split("RESULT", 1)[1].split()
            return {k: float(v) for k, v in (f.split("=") for f in fields)}
    return None


def passed(res, stage, args):
    if res is None:
        return False
    if stage == "helper":
        return res["h_lock_us"] >= 0 and res["h_peak"] <= args.helper_thr
    return res["m_rms"] >= 0 and res["m_slips"] == 0 and abs(res["m_ppm"]) <= args.ppm_tol


def sweep(workdir, stage, grid, scenarios, fixed, args, title):
    keys = KEYS[stage]
    jobs = []
    for cand in grid:
        for scn in scenarios:
            ppm, stage_fs = scn
            gens = {"Tref_fs": round(args.tref_fs * (1 + ppm / 1e6) / 2) * 2, "stage_fs": stage_fs,
                    "sim_us": args.sim_us, "lock_thr": args.lock_thr, "helper_thr": args.helper_thr}
            gens.update(zip(keys, cand))
            gens.update(fixed)
            jobs.append((cand, scn, gens))

    results = [None] * len(jobs)
    done = 0
    with ThreadPoolExecutor(args.jobs) as pool:
        futures = {pool.submit(run, workdir, j[2]): i for i, j in enumerate(jobs)}
        for fut in as_completed(futures):
            results[futures[fut]] = fut.result()
            done += 1
            if sys.stderr.isatty():
                print(f"\r  {title}: {len(grid)} candidates x {len(scenarios)} scenarios, run {done}/{len(jobs)}",
                      end="", file=sys.stderr, flush=True)
    if sys.stderr.isatty():
        print(file=sys.stderr)

    out = os.path.join(workdir, f"tune_{stage}.csv")
    with open(out, "w", newline="") as f:
        w = csv.writer(f)
        cols = sorted(next((r for r in results if r), {}))
        w.writerow(list(keys) + ["ppm", "stage_fs"] + cols)
        for (cand, scn, _), res in zip(jobs, results):
            w.writerow(list(cand) + list(scn) + [res[c] if res else "" for c in cols])

    table = {cand: [] for cand in grid}
    for (cand, scn, _), res in zip(jobs, results):
        table[cand].append((scn, res))
    return table, out


def rank(table, stage, args):
    p = PREFIX[stage]
    entries = []
    for cand, rows in table.items():
        good = [res for _, res in rows if passed(res, stage, args)]
        fails = [scn for scn, res in rows if not passed(res, stage, args)]
        worst = lambda k: max((r[p + k] for r in good), default=float("inf"))
        entries.append({"cand": cand, "fails": fails, "n": len(rows),
                        "lock": worst("lock_us"), "rms": worst("rms"), "peak": worst("peak")})
    order = ("rms", "peak", "lock") if args.rank == "rms" else ("lock", "rms", "peak")
    entries.sort(key=lambda e: (len(e["fails"]),) + tuple(e[k] for k in order))
    shared = set.intersection(*(set(e["fails"]) for e in entries)) if entries else set()
    return entries, shared


def fmt(value, width, digits):
    return f"{'-':>{width}}" if value == float("inf") else f"{value:{width}.{digits}f}"


def show(entries, shared, stage, top):
    keys = KEYS[stage]
    cur = CURRENT[stage]
    print(f"  {'':4}{'  '.join(f'{k:>12}' for k in keys)}  {'pass':>7}  {'lock_us':>8}  {'rms':>6}  {'peak':>5}  other failures")
    shown = entries[:top]
    if not any(e["cand"] == cur for e in shown):
        shown = shown + [e for e in entries if e["cand"] == cur]
    for e in shown:
        tag = "cur" if e["cand"] == cur else f"{entries.index(e) + 1:>3}"
        other = " ".join(label(s) for s in e["fails"] if s not in shared)
        passes = f"{e['n'] - len(e['fails'])}/{e['n']}"
        print(f"  {tag:4}{'  '.join(f'{v:>12}' for v in e['cand'])}  {passes:>7}  {fmt(e['lock'], 8, 1)}"
              f"  {fmt(e['rms'], 6, 2)}  {fmt(e['peak'], 5, 0)}  {other}")
    if shared:
        print(f"\n  fails for every candidate (not fixable by tuning): {' '.join(label(s) for s in sorted(shared))}")


def verdict(entries, stage):
    keys = KEYS[stage]
    best = entries[0]
    cur = next((e for e in entries if e["cand"] == CURRENT[stage]), None)
    print(f"\n  VERDICT ({stage}):", end=" ")
    if best["cand"] == CURRENT[stage]:
        print("keep current " + ", ".join(f"{k}={v}" for k, v in zip(keys, best["cand"])))
    else:
        changes = [f"{k} {c} -> {b}" for k, c, b in zip(keys, CURRENT[stage], best["cand"]) if c != b]
        print("change " + ", ".join(changes))
        if cur is not None:
            print(f"    current: passes {cur['n'] - len(cur['fails'])}/{cur['n']}, rms {fmt(cur['rms'], 0, 2)},"
                  f" lock {fmt(cur['lock'], 0, 1)} us")
            print(f"    best:    passes {best['n'] - len(best['fails'])}/{best['n']}, rms {fmt(best['rms'], 0, 2)},"
                  f" lock {fmt(best['lock'], 0, 1)} us")
    if best["fails"]:
        print(f"    no candidate passes every scenario; best still fails {len(best['fails'])}")
    return best["cand"]


def main():
    ap = argparse.ArgumentParser(description="Tune the SyncE loop coefficients and recommend values")
    ap.add_argument("--stage", choices=["both", "helper", "main"], default="both")
    ap.add_argument("--workdir", default="build/fast", help="screening model")
    ap.add_argument("--confirm-workdir", default="", help="model used to confirm finalists, e.g. build/real")
    ap.add_argument("--confirm", type=int, default=3, help="finalists re-run on the confirm model")
    ap.add_argument("--b", type=ints, help="b grid, e.g. --b=-60,-56")
    ap.add_argument("--g", type=ints, help="g grid")
    ap.add_argument("--shift", type=ints, help="shift grid")
    ap.add_argument("--helper", type=ints, help="fix helper b,g,shift instead of using the helper verdict")
    ap.add_argument("--ppm", type=ints, default=[-2500, -1000, -100, 0, 100, 1000, 2500], help="reference period offsets")
    ap.add_argument("--stage-fs", type=ints, default=[110000, 125000, 150000], help="DCO stage delays in fs")
    ap.add_argument("--tref-fs", type=int, default=8000000)
    ap.add_argument("--sim-us", type=int, default=500)
    ap.add_argument("--ppm-tol", type=float, default=100.0, help="main loop residual frequency error limit")
    ap.add_argument("--lock-thr", type=int, default=8, help="main lock window in time_diff LSB")
    ap.add_argument("--helper-thr", type=int, default=2, help="helper lock window in DCO cycles")
    ap.add_argument("--rank", choices=["rms", "lock"], default="rms", help="order after pass count")
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    ap.add_argument("--top", type=int, default=8)
    args = ap.parse_args()

    scenarios = list(itertools.product(args.ppm, args.stage_fs))
    stages = ["helper", "main"] if args.stage == "both" else [args.stage]
    helper_pick = tuple(args.helper) if args.helper else CURRENT["helper"]
    lsb_ps = args.tref_fs / 1000 / 65

    print("SyncE loop tuner")
    print(f"  scenarios: reference offset {', '.join(f'{p:+d}' for p in args.ppm)} ppm"
          f" x DCO stage delay {', '.join(f'{s / 1000:g}' for s in args.stage_fs)} ps")
    print(f"  pass: helper locks with |phase| <= {args.helper_thr} DCO cycles;"
          f" main has no cycle slips and |freq error| <= {args.ppm_tol:g} ppm")
    print(f"  rms/peak: worst steady-state phase error over passing scenarios"
          f" (helper in DCO cycles, main in LSB ~{lsb_ps:.0f} ps); lock_us: worst lock time")

    for stage in stages:
        fixed = {} if stage == "helper" else dict(zip(KEYS["helper"], helper_pick))
        dflt = GRID[stage]
        grid = list(itertools.product(args.b or dflt[0], args.g or dflt[1], args.shift or dflt[2]))
        if CURRENT[stage] not in grid:
            grid.append(CURRENT[stage])

        print(f"\n== {stage} loop" + (f" (helper fixed at {','.join(map(str, helper_pick))})" if fixed else ""))
        table, out = sweep(args.workdir, stage, grid, scenarios, fixed, args, "screen")
        entries, shared = rank(table, stage, args)
        print(f"  screened on {args.workdir}:")
        show(entries, shared, stage, args.top)

        if args.confirm_workdir and args.confirm > 0:
            finalists = [e["cand"] for e in entries[:args.confirm]]
            if CURRENT[stage] not in finalists:
                finalists.append(CURRENT[stage])
            table, out = sweep(args.confirm_workdir, stage, finalists, scenarios, fixed, args, "confirm")
            entries, shared = rank(table, stage, args)
            print(f"\n  confirmed on {args.confirm_workdir}:")
            show(entries, shared, stage, args.top)

        pick = verdict(entries, stage)
        print(f"  all runs: {out}")
        if stage == "helper" and not args.helper:
            helper_pick = pick


if __name__ == "__main__":
    main()
