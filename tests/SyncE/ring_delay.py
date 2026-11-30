import argparse
import os
import subprocess
import sys

RINGS = {"main": "pll|dco", "helper": "pll|phase_detect|helper_pll|dco"}


def windows_path(path):
    return subprocess.run(["wslpath", "-w", path], capture_output=True, text=True, check=True).stdout.strip()


def measure(args):
    tcl = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ring_delay.tcl")
    if args.sta.lower().endswith(".exe"):
        tcl = windows_path(tcl)
    cmd = [args.sta, "-t", tcl, str(args.select_delay), str(args.fix_len), args.corner or "-"] + list(RINGS.values())
    proc = subprocess.run(cmd, cwd=args.project, capture_output=True, text=True)
    lines = [l for l in proc.stdout.splitlines() if l.startswith("RING ")]
    if not lines:
        print(proc.stdout[-2000:] + proc.stderr[-2000:])
        sys.exit("quartus_sta produced no ring data; compile the project in Quartus first")
    rings = {}
    for line in lines:
        parts = line.split()
        hops = {}
        for kv in parts[2:]:
            k, v = kv.split("=")
            hops[k] = None if v == "none" else float(v)
        rings[parts[1]] = hops
    return rings


def periods(hops, args):
    taps = {i: hops[f"t{i}"] for i in range(1, args.select_delay - 1)}
    fixed = [hops[f"f{i}"] for i in range(args.fix_len - 1)]
    tail = [hops["tf"], hops["fl"]]
    stages = list(taps.values()) + fixed
    if None in stages + tail:
        return None, stages
    loop = hops["tf"] + sum(fixed) + hops["fl"]
    out = {}
    for code in range(args.select_delay - 1):
        entry = hops.get(f"a{code + 1}")
        if entry is not None:
            out[code] = 2 * (entry + sum(taps[i] for i in range(code + 1, args.select_delay - 1)) + loop)
    return out, stages


def main():
    ap = argparse.ArgumentParser(description="Measure ring DCO stage delays and frequency from the compiled Quartus project")
    ap.add_argument("--sta", required=True, help="path to quartus_sta (or quartus_sta.exe)")
    ap.add_argument("--project", required=True, help="directory holding syncE.qpf")
    ap.add_argument("--select-delay", type=int, default=15)
    ap.add_argument("--fix-len", type=int, default=3)
    ap.add_argument("--target-ns", type=float, default=8.0)
    ap.add_argument("--corner", default="", help="timing model, e.g. 7_slow_1200mv_0c or MIN_fast_1200mv_0c (default: slow 85C)")
    args = ap.parse_args()

    rings = measure(args)
    print(f"Ring DCO delays from the Quartus timing netlist ({args.corner or 'slow 85C'} model, max of rise/fall per hop: pessimistic)")
    table = {}
    for label, path in RINGS.items():
        hops = rings.get(path)
        print(f"\n== {label} ring ({path})")
        if hops is None:
            print("  not found")
            continue
        per, stages = periods(hops, args)
        known = [s for s in stages if s is not None]
        if known:
            print(f"  per stage: mean {1000 * sum(known) / len(known):.0f} ps, min {1000 * min(known):.0f} ps,"
                  f" max {1000 * max(known):.0f} ps over {len(known)} stages")
        if per is None:
            missing = [k for k, v in hops.items() if v is None]
            print(f"  could not resolve hops: {' '.join(missing)}")
            continue
        inside = min(per.values()) <= args.target_ns <= max(per.values())
        closest = min(per, key=lambda c: abs(per[c] - args.target_ns))
        for code in sorted(per):
            mark = "  <- target" if inside and code == closest else ""
            print(f"  code {code:2d}: period {per[code]:6.2f} ns  {1000 / per[code]:6.1f} MHz{mark}")
        table[label] = per

    if len(table) == 2:
        diffs = [(table["helper"][c] - table["main"][c]) / table["main"][c] * 100 for c in table["main"] if c in table["helper"]]
        print(f"\nhelper vs main period: {min(diffs):+.2f}% to {max(diffs):+.2f}% across codes (+ = helper slower)")
    reachable = [p for per in table.values() for p in per.values()]
    if reachable and not min(reachable) <= args.target_ns <= max(reachable):
        print(f"target period {args.target_ns:g} ns is outside the measured range"
              f" {min(reachable):.2f}-{max(reachable):.2f} ns")


if __name__ == "__main__":
    main()
