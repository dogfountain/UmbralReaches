#!/usr/bin/env python3
"""GPU cost per view from the AGX driver's utilisation counters: the locked-screen method (10 Dec).

While the Mac's screen is locked the Metal HUD writes nothing and presents are held to ~120 Hz (8.33 ms), so zz/perf_hud.py
has no input. `ioreg -r -c AGXAccelerator` still reports "Device / Renderer / Tiler Utilization %" (the share of wall time the
GPU was busy), so GPU ms per frame ~= device utilisation x mean frame interval. When the GPU is faster than the 8.33 ms hold,
that is its time per frame; when frames run longer than 8.33 ms the GPU (or the CPU) is the limit and utilisation says which.
The counters cover the whole GPU: any other GPU work on the machine (another window, a headless bake) is counted too.

  python3 zz/perf_util.py run LOG -- tools/run_capture.sh godot --path . res://zz/perf_tour.tscn -- <perf_tour args>
      runs the command with its stdout+stderr in LOG, samples ioreg every ~120 ms into LOG.util ("epoch_ms dev ren til"),
      then prints the report
  python3 zz/perf_util.py report LOG      the per-view table from LOG's PERFWIN lines (wall times) and LOG.util

Per view (PERFWIN <name> <f0> <f1> <unix t0> <unix t1>, the first 0.5 s skipped): mean device / renderer / tiler %, the mean
frame interval, and gpu ms = device % x interval. The HUD method (perf_hud.py) stays the reference once the screen is unlocked:
`ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked` -> false.
"""
import re
import subprocess
import sys
import threading
import time

RE = re.compile(r'"(Device|Renderer|Tiler) Utilization %"=(\d+)')


def sample(path, stop):
    with open(path, "w") as f:
        while not stop.is_set():
            t = time.time()
            out = subprocess.run(["ioreg", "-r", "-c", "AGXAccelerator", "-w0", "-d1"], capture_output=True, text=True).stdout
            v = dict(RE.findall(out))
            if len(v) == 3:
                f.write("%d %s %s %s\n" % (int(t * 1000), v["Device"], v["Renderer"], v["Tiler"]))
                f.flush()
            stop.wait(max(0.0, 0.12 - (time.time() - t)))


def report(log):
    s = [tuple(map(float, l.split())) for l in open(log + ".util") if len(l.split()) == 4]
    print("view                                   n   dev%   ren%   til%  frame ms  gpu ms (dev x frame)")
    for line in open(log, errors="replace"):
        m = re.match(r"PERFWIN (\S+) (\d+) (\d+) ([0-9.]+) ([0-9.]+)", line)
        if not m:
            continue
        name, f0, f1, t0, t1 = m.group(1), int(m.group(2)), int(m.group(3)), float(m.group(4)), float(m.group(5))
        w = [x for x in s if (t0 + 0.5) * 1000 <= x[0] <= t1 * 1000]
        if not w or f1 <= f0:
            print("%-36s  no samples" % name)
            continue
        dev, ren, til = (sum(x[i] for x in w) / len(w) for i in (1, 2, 3))
        fr = (t1 - t0) * 1000 / (f1 - f0)
        print("%-36s %3d  %5.1f %5.1f %5.1f  %7.2f  %6.2f" % (name, len(w), dev, ren, til, fr, dev / 100 * fr))


if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) >= 3 and a[0] == "run" and a[2] == "--":
        stop = threading.Event()
        th = threading.Thread(target=sample, args=(a[1] + ".util", stop))
        th.start()
        try:
            with open(a[1], "w") as f:
                rc = subprocess.run(a[3:], stdout=f, stderr=subprocess.STDOUT).returncode
        finally:
            stop.set()
            th.join()
        report(a[1])
        sys.exit(rc)
    elif len(a) == 2 and a[0] == "report":
        report(a[1])
    else:
        sys.exit(__doc__)
