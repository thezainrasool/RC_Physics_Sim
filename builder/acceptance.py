"""Audit the saved evidence separately from regression tests. Exits 1 for unmet targets."""

import csv, json, sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
v = root / "validation"
d = root / "aircraft/aeroscout_s2"


def read(f):
    return json.loads(f.read_text())


def audit():
    results = {}
    coeff = read(d / "coefficients.json")
    with (v / "convergence.csv").open() as f:
        rows = list(csv.DictReader(f))
    with (v / "sensitivity.csv").open() as f:
        finest = list(csv.DictReader(f))[-1]
    for key in ["Clp", "Cmq", "Cnr"]:
        for ref in (rows[-1], finest):
            gap = abs(coeff[key] / float(ref[key]) - 1) * 100
            results[f"{key} vs {ref['panels']} panels"] = gap < 2
    for key, row in read(v / "rascal.json")["raw"].items():
        results["Rascal " + key] = abs(row["error_pct"]) <= 20
    checks = v / "flight-checks.json"
    if checks.exists():
        for name, group in read(checks).items():
            for key, row in group.items():
                if row.get("passed") is not None:
                    results[f"Check {name} {key}"] = row["passed"]
    flights = read(d / "flights/results.json")
    for key in ["takeoff", "landing", "cruise", "loop", "barrel_roll"]:
        results["AeroScout " + key] = flights.get(key, {}).get("passed", False)
    for key, ok in results.items():
        print("PASS" if ok else "MISS", key)
    return all(results.values())


if __name__ == "__main__":
    sys.exit(0 if audit() else 1)
