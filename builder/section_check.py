"""Optional independent XFOIL vs NeuralFoil comparison using the same profile."""

import argparse
import csv
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from geometry import airfoil


def compare(executable, out):
    results = []
    foil = airfoil("naca2412")
    for re in (100000, 200000, 400000):
        with tempfile.TemporaryDirectory() as folder:
            np.savetxt(
                Path(folder) / "foil.dat",
                foil.coordinates,
                header="NACA2412",
                comments="",
            )
            command = f"PLOP\nG\n\nLOAD foil.dat\nPANE\nOPER\nVISC {re}\nITER 200\nPACC\npolar.dat\n\nASEQ -4 14 1\nPACC\n\nQUIT\n"
            sub = subprocess.run(
                [executable],
                cwd=folder,
                input=command,
                text=True,
                capture_output=True,
                timeout=90,
            )
            if sub.returncode:
                raise RuntimeError(sub.stderr[-1200:])
            points = {}
            for line in (
                (Path(folder) / "polar.dat")
                .read_text()
                .split("------")[-1]
                .splitlines()
            ):
                try:
                    a, cl, cd, _, cm = map(float, line.split()[:5])
                    points[a] = (cl, cd, cm)
                except ValueError:
                    continue
            if len(points) < 8:
                raise RuntimeError("Insufficient polar data")
        angles = np.arange(-4.0, 15.0)
        nf = foil.get_aero_from_neuralfoil(
            alpha=angles, Re=re, model_size="large", include_360_deg_effects=False
        )
        for i, a in enumerate(angles):
            row = dict(
                Re=re,
                alpha_deg=a,
                confidence=nf["analysis_confidence"][i],
                converged=a in points,
            )
            for j, key in enumerate(["CL", "CD", "CM"]):
                row[key + "_nf"] = nf[key][i]
                row[key + "_xf"] = points[a][j] if a in points else ""
            results.append(row)
    with open(out, "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=results[0])
        w.writeheader()
        w.writerows(results)
    for lo, hi in [(-4, 8), (9, 14)]:
        data = [r for r in results if lo <= r["alpha_deg"] <= hi and r["converged"]]
        print(
            lo,
            hi,
            len(data),
            {
                k: float(np.mean([abs(r[k + "_xf"] - r[k + "_nf"]) for r in data]))
                for k in ("CL", "CD", "CM")
            },
        )


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--xfoil", default="xfoil")
    cli.add_argument("--out", default="validation/sections.csv")
    args = cli.parse_args()
    compare(args.xfoil, args.out)
