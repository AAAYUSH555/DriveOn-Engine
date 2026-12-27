"""Summarize warmed samples. Example: python vehicle_lab/profile_results.py before after"""
import csv
import re
import sys
from pathlib import Path
from statistics import mean, median, quantiles

folder = Path(__file__).resolve().parents[1] / ".driveon" / "profiles"


def pct(values):
    return median(values), quantiles(values, n=100, method="inclusive")[94]


def summarize(path):
    log = path.with_suffix(".log").read_text()
    assert "BENCH_DONE" in log, path
    windows = [(int(a), int(b)) for a, b in re.findall(r"WINDOW [1-9]\d* (\d+) (\d+)", log)]
    render = "render=true" in log
    if render:
        with open(str(path) + ".frames") as f:
            rows = list(csv.DictReader(f))
        runs = [[{k: float(r[k]) for k in ("wall_us", "cpu_ms", "gpu_ms")}
                 for r in rows if int(r["run"]) == i] for i in range(1, 4)]
        assert all(len(r) == 112 for r in runs), list(map(len, runs))
        key = "wall_us"
    else:
        with path.open() as f:
            rows = {int(r["tick"]): {k: int(v) for k, v in r.items()} for r in csv.DictReader(f)}
        runs = [[rows[t] for t in range(a, b + 1)] for a, b in windows]
        assert len(runs) == 5 and all(len(r) == 450 for r in runs)
        key = "total_us"
    data = sum(runs, [])
    print(path.stem, len(data), "samples | median/p95 ms")
    if not render:
        for r in data:
            r["soil_us"] = r["stamp_us"] + r["publish_us"]
        print("  mean full/mid/far, rays, tiles", *(round(mean(r[k] for r in data), 2)
              for k in ("full", "mid", "far", "rays", "tiles")))
    for col in data[0]:
        if col.endswith(("_us", "_ms")):
            values = [r[col] / (1000 if col.endswith("_us") else 1) for r in data]
            print(" ", col.split("_")[0], "%.3f/%.3f" % pct(values), "mean %.3f" % mean(values))
    print("  windows", " ".join("%.3f/%.3f" % pct([r[key] / 1000 for r in w]) for w in runs))
    if not render:
        print("  over 8.33 ms: %.1f%%" % (100 * mean(r[key] > 1e6 / 120 for r in data)))


for label in sys.argv[1:]:
    for path in sorted(folder.glob(label + "-*.csv")):
        summarize(path)
