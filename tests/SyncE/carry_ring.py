import argparse
import os
import re
import subprocess
import sys
from functools import lru_cache


def windows_path(path):
    return subprocess.run(["wslpath", "-w", path], capture_output=True, text=True, check=True).stdout.strip()


def script(name, exe):
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), name)
    return windows_path(path) if exe.lower().endswith(".exe") else path


def run(cmd, cwd, what):
    proc = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    if proc.returncode != 0:
        print((proc.stdout + proc.stderr)[-3000:])
        sys.exit(f"{what} failed")
    return proc.stdout


def periods(edges, start, entry_re):
    graph = {}
    for src, dst, rr, ff, rf, fr in edges:
        graph.setdefault(src, []).append((dst, max(rr + ff, rf + fr)))

    sys.setrecursionlimit(10000)

    @lru_cache(maxsize=None)
    def to_start(node):
        best = None
        for dst, w in graph.get(node, []):
            rest = 0.0 if dst == start else to_start(dst)
            if rest is not None and (best is None or w + rest > best):
                best = w + rest
        return best

    out = {}
    for dst, w in graph.get(start, []):
        m = re.search(entry_re, dst)
        if not m:
            continue
        rest = to_start(dst)
        if rest is not None:
            out[int(m.group(1))] = w + rest
    return out


def main():
    ap = argparse.ArgumentParser(description="Build and measure the carry chain ring probe in Quartus")
    ap.add_argument("--sh", required=True)
    ap.add_argument("--sta", required=True)
    ap.add_argument("--project", required=True)
    ap.add_argument("--build", action="store_true", help="create and compile the ring probe first")
    ap.add_argument("--target-ns", type=float, default=8.0)
    ap.add_argument("--corners", default="7_slow_1200mv_85c,7_slow_1200mv_0c,MIN_fast_1200mv_0c",
                    help="timing models to measure, comma separated")
    args = ap.parse_args()

    if args.build:
        run([args.sh, "-t", script("carry_project.tcl", args.sh), "carryRing"], args.project, "project setup")
        run([args.sh, "--flow", "compile", "carryRing"], args.project, "ring compile")

    corners = {}
    for corner in args.corners.split(","):
        out = run([args.sta, "-t", script("carry_ring.tcl", args.sta), "carryRing", "lpback|combout", corner],
                  args.project, f"timing analysis ({corner})")
        edges = []
        for line in out.splitlines():
            if line.startswith("EDGE "):
                p = line.split()
                edges.append((p[1], p[2], float(p[3]), float(p[4]), float(p[5]), float(p[6])))
        per = periods(edges, "lpback|combout", r"^inject\[(\d+)\]")
        if not per:
            sys.exit("no ring loops found; build the probe with --build (make carry_ring) first")
        corners[corner] = per
    for corner, per in corners.items():
        report(corner, per, args)
    summary(corners, args)


def report(corner, per, args):

    ks = sorted(per)
    steps = [per[ks[i]] - per[ks[i + 1]] for i in range(len(ks) - 1)]
    typical = sorted(steps)[len(steps) // 2]
    print(f"\n== {corner} (rise + fall delays summed around the loop)")
    print(f"  entry points {ks[0]}-{ks[-1]}: period {per[ks[0]]:.2f} ns (entry {ks[0]}, longest) to"
          f" {per[ks[-1]]:.2f} ns (entry {ks[-1]}, shortest)")
    print(f"  fixed overhead (shortest loop): {per[ks[-1]]:.2f} ns period = {per[ks[-1]] / 2:.2f} ns per half period")
    print(f"  step per entry: median {1000 * typical:.0f} ps of period, min {1000 * min(steps):.0f}, max {1000 * max(steps):.0f}")
    big = [(ks[i], ks[i + 1], s) for i, s in enumerate(steps) if s > 1.5 * typical]
    if big:
        print("  large steps (logic block crossings): " + ", ".join(f"{a}->{b} {1000 * s:.0f} ps" for a, b, s in big))
    neg = [(ks[i], ks[i + 1], s) for i, s in enumerate(steps) if s <= 0]
    if neg:
        print("  non-monotonic: " + ", ".join(f"{a}->{b} {1000 * s:.0f} ps" for a, b, s in neg))
    near = min(ks, key=lambda k: abs(per[k] - args.target_ns))
    print(f"  target {args.target_ns:g} ns: nearest entry {near} ({per[near]:.2f} ns), one step = {100 * typical / per[near]:.2f}%")


def summary(corners, args):
    print(f"\n== does {args.target_ns:g} ns stay inside the tuning range at every corner?")
    for corner, per in corners.items():
        lo, hi = min(per.values()), max(per.values())
        inside = lo <= args.target_ns <= hi
        below = 100 * (args.target_ns - lo) / args.target_ns
        above = 100 * (hi - args.target_ns) / args.target_ns
        print(f"  {corner:20s} range {lo:5.2f}-{hi:5.2f} ns  {'ok' if inside else 'NO'}"
              f"  margin {below:+5.1f}% faster / {above:+5.1f}% slower")


if __name__ == "__main__":
    main()
