import argparse
import itertools

from simlib import CURRENT, KEYS, PREFIX, add_scenario_args, fmt, header, ints, passed, scenarios, sweep

GRID = {
    "helper": ([-60, -56, -52, -48], [32, 48, 64, 96], [4]),
    "main": ([-63, -62, -60, -56], [8, 16, 24, 32], [3]),
}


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


def show(entries, shared, stage, top):
    keys = KEYS[stage]
    cur = CURRENT[stage]
    print(f"  {'':4}{'  '.join(f'{k:>12}' for k in keys)}  {'pass':>7}  {'lock_us':>8}  {'rms':>6}  {'peak':>5}")
    shown = entries[:top]
    if not any(e["cand"] == cur for e in shown):
        shown = shown + [e for e in entries if e["cand"] == cur]
    for e in shown:
        tag = "cur" if e["cand"] == cur else f"{entries.index(e) + 1:>3}"
        passes = f"{e['n'] - len(e['fails'])}/{e['n']}"
        print(f"  {tag:4}{'  '.join(f'{v:>12}' for v in e['cand'])}  {passes:>7}  {fmt(e['lock'], 8, 1)}"
              f"  {fmt(e['rms'], 6, 2)}  {fmt(e['peak'], 5, 0)}")
    if shared and len(entries) > 1:
        print(f"  {len(shared)} scenarios fail for every candidate, so tuning these coefficients cannot fix them")


def better(best, cur, min_gain):
    if len(best["fails"]) != len(cur["fails"]):
        return len(best["fails"]) < len(cur["fails"])
    if cur["rms"] == float("inf"):
        return False
    return best["rms"] < cur["rms"] * (1 - min_gain)


def verdict(entries, stage, args, model):
    keys = KEYS[stage]
    best = entries[0]
    cur = next((e for e in entries if e["cand"] == CURRENT[stage]), None)
    change = cur is not None and best["cand"] != cur["cand"] and better(best, cur, args.min_gain)
    pick = best if change or cur is None else cur

    print(f"\n  VERDICT ({stage}, {model}):", end=" ")
    if change:
        print("change " + ", ".join(f"{k} {c} -> {b}" for k, c, b in zip(keys, cur["cand"], best["cand"]) if c != b))
        for name, e in (("current", cur), ("best", best)):
            print(f"    {name + ':':9}passes {e['n'] - len(e['fails'])}/{e['n']}, rms {fmt(e['rms'], 0, 2)},"
                  f" lock {fmt(e['lock'], 0, 1)} us")
    else:
        print("keep current " + ", ".join(f"{k}={v}" for k, v in zip(keys, pick["cand"])))
        if cur is not None and best["cand"] != cur["cand"]:
            print(f"    best alternative {'/'.join(map(str, best['cand']))} is not meaningfully better"
                  f" (needs fewer failures or rms {args.min_gain:.0%} lower)")
    if pick["fails"]:
        print(f"    {len(pick['fails'])} of {pick['n']} scenarios still fail; run make range_test to see which")
    return pick["cand"]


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
    ap.add_argument("--rank", choices=["rms", "lock"], default="rms", help="order after pass count")
    ap.add_argument("--top", type=int, default=8)
    ap.add_argument("--min-gain", type=float, default=0.10, help="rms improvement needed to recommend a change")
    add_scenario_args(ap)
    args = ap.parse_args()

    stages = ["helper", "main"] if args.stage == "both" else [args.stage]
    helper_pick = tuple(args.helper) if args.helper else CURRENT["helper"]

    header(args, "SyncE loop tuner")
    print(f"  rms/peak: worst steady-state phase error over passing scenarios"
          f" (helper in DCO cycles, main in LSB ~{args.tref_fs / 1000 / 65:.0f} ps); lock_us: worst lock time")

    for stage in stages:
        scns = scenarios(args, stage)
        fixed = {} if stage == "helper" else dict(zip(KEYS["helper"], helper_pick))
        dflt = GRID[stage]
        cands = list(itertools.product(args.b or dflt[0], args.g or dflt[1], args.shift or dflt[2]))
        if CURRENT[stage] not in cands:
            cands.append(CURRENT[stage])

        print(f"\n== {stage} loop" + (f" (helper fixed at {','.join(map(str, helper_pick))})" if fixed else ""))
        table, out = sweep(args.workdir, stage, cands, scns, fixed, args, "screen", "tune")
        entries, shared = rank(table, stage, args)
        print(f"  screened on {args.workdir}:")
        show(entries, shared, stage, args.top)

        if args.confirm_workdir and args.confirm > 0:
            finalists = [e["cand"] for e in entries[:args.confirm]]
            if CURRENT[stage] not in finalists:
                finalists.append(CURRENT[stage])
            table, out = sweep(args.confirm_workdir, stage, finalists, scns, fixed, args, "confirm", "tune")
            entries, shared = rank(table, stage, args)
            print(f"\n  confirmed on {args.confirm_workdir}:")
            show(entries, shared, stage, args.top)

        pick = verdict(entries, stage, args, args.confirm_workdir or args.workdir)
        print(f"  all runs: {out}")
        if stage == "helper" and not args.helper:
            helper_pick = pick


if __name__ == "__main__":
    main()
