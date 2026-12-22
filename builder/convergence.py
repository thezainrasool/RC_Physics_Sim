"""Compare resolution levels on the same configuration."""

import argparse
import csv
import time
from pathlib import Path

import aero
import mass_props
import schema
import vlm


def study(file, speed, path, h=0.01, spacing="uniform", core=1e-12, wake=0.02):
    p = schema.load(file)
    plane = aero.airplane(p, mass_props.compute(p))
    rows = []
    for s, c in vlm.LEVELS:
        start = time.perf_counter()
        row = vlm.solve(plane, speed, s, c, h, spacing, core, wake)
        row["seconds"] = time.perf_counter() - start
        print(row, flush=True)
        rows.append(row)
    keys = ["Clp", "Cmq", "Cnr"]
    for i, row in enumerate(rows):

        def diff(a, b):
            return max(abs(a[k] - b[k]) / max(abs(b[k]), 1e-10) * 100 for k in keys)

        row["max_error_pct"] = diff(row, rows[-1])
        row["next_change_pct"] = diff(row, rows[i + 1]) if i < len(rows) - 1 else ""
    path.parent.mkdir(exist_ok=True, parents=True)
    with path.open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=rows[0])
        w.writeheader()
        w.writerows(rows)
    return rows


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("plane")
    cli.add_argument("--speed", type=float, default=14)
    cli.add_argument("--out", type=Path, default=Path("convergence.csv"))
    cli.add_argument(
        "--spacing", choices=["cosine", "mixed", "uniform"], default="uniform"
    )
    cli.add_argument("--core", type=float, default=1e-12)
    cli.add_argument("--wake", type=float, default=0.02)
    args = cli.parse_args()
    study(
        args.plane,
        args.speed,
        args.out,
        spacing=args.spacing,
        core=args.core,
        wake=args.wake,
    )
