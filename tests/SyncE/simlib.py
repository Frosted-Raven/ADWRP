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
    "holdover": ("b_coef", "g_coef", "g_shift"),
}
PREFIX = {"helper": "h_", "main": "m_"}
SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "src", "SyncE", "mainPll.vhd")


def defaults(path):
    text = open(path).read()
    found = dict(re.findall(r"(\w+)\s*:\s*(?:integer|natural)\s*:=\s*(-?\d+)", text))
    return {stage: tuple(int(found[k]) for k in keys) for stage, keys in KEYS.items()}


CURRENT = defaults(SOURCE)


def ints(text):
    return [int(x) for x in text.split(",")]


def add_scenario_args(ap):
    ap.add_argument("--ppm", type=ints, default=[-2500, -1000, -100, 0, 100, 1000, 2500], help="reference period offsets")
    ap.add_argument("--stage-fs", type=ints, default=[500000, 575000, 650000], help="DCO stage delays in fs")
    ap.add_argument("--mismatch", type=ints, default=[-20000, -10000, 0, 10000, 20000],
                    help="main ring stage delay offset from the helper ring in ppm, main stage only")
    ap.add_argument("--tref-fs", type=int, default=8000000)
    ap.add_argument("--sim-us", type=int, default=500)
    ap.add_argument("--ppm-tol", type=float, default=100.0, help="main loop residual frequency error limit")
    ap.add_argument("--lock-thr", type=int, default=8, help="main lock window in phase error LSB")
    ap.add_argument("--helper-thr", type=int, default=2, help="helper lock window in DCO cycles")
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    ap.add_argument("--drop-us", type=int, default=300, help="holdover test: reference dropout start")
    ap.add_argument("--drop-len-us", type=int, default=20, help="holdover test: dropout length, 0 skips the test")
    ap.add_argument("--detect-max", type=float, default=2.0, help="holdover pass: max us to enter holdover")
    ap.add_argument("--drift-max", type=float, default=100.0, help="holdover pass: max |ppm| drift during holdover")
    ap.add_argument("--step-max", type=float, default=50.0, help="holdover pass: max |ppm| step when the reference returns")
    ap.add_argument("--relock-max", type=float, default=100.0, help="holdover pass: max us to relock after return")


def scenarios(args, stage):
    mism = args.mismatch if stage == "main" else [0]
    return list(itertools.product(args.ppm, args.stage_fs, mism))


def header(args, title):
    print(title)
    print(f"  scenarios: reference offset {', '.join(f'{p:+d}' for p in args.ppm)} ppm"
          f" x DCO stage delay {', '.join(f'{s / 1000:g}' for s in args.stage_fs)} ps")
    print(f"  main loop also: main ring offset from helper ring {', '.join(f'{m / 1e4:+g}' for m in args.mismatch)} %"
          f" (+ = main ring slower)")
    print(f"  pass: helper locks with |phase| <= {args.helper_thr} DCO cycles;"
          f" main has no cycle slips, |freq error| <= {args.ppm_tol:g} ppm and is_locked holds through the last quarter")
    if args.drop_len_us > 0:
        print(f"  holdover: reference off at {args.drop_us} us for {args.drop_len_us} us; pass if holdover within"
              f" {args.detect_max:g} us, |drift| <= {args.drift_max:g} ppm, |step| <= {args.step_max:g} ppm,"
              f" relock within {args.relock_max:g} us")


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
    if stage == "holdover":
        return (0 <= res["d_detect_us"] <= args.detect_max and abs(res["d_drift_ppm"]) <= args.drift_max
                and abs(res["d_step_ppm"]) <= args.step_max and 0 <= res["d_relock_us"] <= args.relock_max)
    return (res["m_rms"] >= 0 and res["m_slips"] == 0 and abs(res["m_ppm"]) <= args.ppm_tol
            and res["m_drops"] == 0)


def reason(res, stage, args):
    if res is None:
        return "?"
    if passed(res, stage, args):
        return "."
    if stage == "helper":
        return "L" if res["h_lock_us"] < 0 else "P"
    if stage == "holdover":
        if not 0 <= res["d_detect_us"] <= args.detect_max:
            return "D"
        if abs(res["d_drift_ppm"]) > args.drift_max:
            return "H"
        if abs(res["d_step_ppm"]) > args.step_max:
            return "J"
        return "R"
    if res["m_rms"] < 0:
        return "N"
    if res["m_slips"] > 0:
        return "S"
    return "F" if abs(res["m_ppm"]) > args.ppm_tol else "U"


def sweep(workdir, stage, cands, scns, fixed, args, title, name):
    keys = KEYS[stage]
    jobs = []
    for cand in cands:
        for scn in scns:
            ppm, stage_fs, mismatch = scn
            gens = {"Tref_fs": round(args.tref_fs * (1 + ppm / 1e6) / 2) * 2, "stage_fs": stage_fs,
                    "mismatch_ppm": mismatch, "sim_us": args.sim_us,
                    "lock_thr": args.lock_thr, "helper_thr": args.helper_thr}
            if stage == "holdover":
                gens.update({"drop_us": args.drop_us, "drop_len_us": args.drop_len_us})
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
                print(f"\r  {title}: {len(cands)} candidates x {len(scns)} scenarios, run {done}/{len(jobs)}",
                      end="", file=sys.stderr, flush=True)
    if sys.stderr.isatty():
        print(file=sys.stderr)

    out = os.path.join(workdir, f"{name}_{stage}.csv")
    with open(out, "w", newline="") as f:
        w = csv.writer(f)
        cols = sorted(next((r for r in results if r), {}))
        w.writerow(list(keys) + ["ppm", "stage_fs", "mismatch_ppm"] + cols)
        for (cand, scn, _), res in zip(jobs, results):
            w.writerow(list(cand) + list(scn) + [res[c] if res else "" for c in cols])

    table = {cand: [] for cand in cands}
    for (cand, scn, _), res in zip(jobs, results):
        table[cand].append((scn, res))
    return table, out


def fmt(value, width, digits):
    return f"{'-':>{width}}" if value == float("inf") else f"{value:{width}.{digits}f}"


def grid(cand, rows, stage, args, title):
    cells = {scn: reason(res, stage, args) for scn, res in rows}
    ppms = sorted({c[0] for c in cells})
    delays = sorted({c[1] for c in cells})
    mism = sorted({c[2] for c in cells})
    pad = max(0, (8 - 4 * len(mism)) // 2)
    width = 4 * len(mism) + 2 * pad
    passes = sum(v == "." for v in cells.values())
    print(f"\n  {title} {'/'.join(map(str, cand))}: {passes}/{len(cells)} pass")
    print(f"  {'stage delay':>11}" + "".join(f"{f'{d / 1000:g} ps':^{width}}  " for d in delays))
    if len(mism) > 1:
        print(f"  {'mismatch %':>11}" + "".join(" " * pad + "".join(f"{m / 1e4:>+4g}" for m in mism) + " " * pad + "  "
                                                for _ in delays))
    for p in ppms:
        print(f"  {f'{p:+d} ppm':>11}" + "".join(" " * pad + "".join(f"{cells[(p, d, m)]:>4}" for m in mism) + " " * pad + "  "
                                                for d in delays))
    return passes, len(cells)


def legend(stage):
    detail = {"helper": "L no lock  P phase over limit",
              "main": "N no updates (outside DDMTD window)  S cycle slips  F frequency error  U lock drops",
              "holdover": "D holdover late or missing  H drift too large  J step on return  R slow or no relock"}[stage]
    print(f"  legend: . pass  {detail}  ? sim failed")
