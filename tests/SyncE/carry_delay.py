import argparse
import os
import subprocess
import sys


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


def slope(xs, ys):
    mx = sum(xs) / len(xs)
    my = sum(ys) / len(ys)
    return sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / sum((x - mx) ** 2 for x in xs)


def main():
    ap = argparse.ArgumentParser(description="Build and measure the carry chain probe in Quartus")
    ap.add_argument("--sh", required=True, help="path to quartus_sh (or quartus_sh.exe)")
    ap.add_argument("--sta", required=True, help="path to quartus_sta (or quartus_sta.exe)")
    ap.add_argument("--project", required=True, help="directory holding carryProbe.vhd")
    ap.add_argument("--taps", type=int, default=64)
    ap.add_argument("--build", action="store_true", help="create and compile the probe project first")
    args = ap.parse_args()

    if args.build:
        run([args.sh, "-t", script("carry_project.tcl", args.sh), "carryProbe"], args.project, "project setup")
        run([args.sh, "--flow", "compile", "carryProbe"], args.project, "probe compile")

    out = run([args.sta, "-t", script("carry_delay.tcl", args.sta), str(args.taps)], args.project, "timing analysis")
    rows = [l.split() for l in out.splitlines() if l.startswith("TAP ")]
    if not rows or any("none" in r for r in rows):
        sys.exit("no tap timing found; build the probe with --build (make carry_probe) first")
    idx = [int(r[1]) for r in rows]
    direct = [float(r[2]) for r in rows]
    via = [float(r[3]) for r in rows]

    hop = slope(idx, direct)
    print("Carry chain probe (slow 85C model)")
    print(f"  taps {idx[0]}-{idx[-1]}: arrival {direct[0]:.3f} -> {direct[-1]:.3f} ns, fitted {1000 * hop:.1f} ps per hop")
    for start in range(0, len(idx), 16):
        xs, ys = idx[start:start + 16], direct[start:start + 16]
        if len(xs) > 2:
            print(f"  taps {xs[0]:2d}-{xs[-1]:2d}: mean arrival {sum(ys) / len(ys):.3f} ns, local {1000 * slope(xs, ys):.0f} ps per hop")
    mux = [v - d for d, v in zip(direct, via)]
    print(f"  {args.taps}:1 tap mux adds {sum(mux) / len(mux):.2f} ns on average ({min(mux):.2f}-{max(mux):.2f})")
    print(f"  half period budget at 125 MHz is 4.00 ns; that is {4.0 / hop:.0f} hops if nothing else were in the loop")


if __name__ == "__main__":
    main()
