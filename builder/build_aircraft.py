import os

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
import argparse
import json
import shutil
from pathlib import Path

import aero
import flight
import jsbsim_writer
import mass_props
import mesh_builder
import report
import schema
import viewer
import yaml

ROOT = Path(__file__).resolve().parents[1]


def build(file, speed=14.0, root=ROOT, mode="both"):
    if not 0 < speed < float("inf"):
        raise ValueError("Analysis speed must be positive and finite")
    p = schema.load(file)
    m = mass_props.compute(p)
    path = root / "aircraft" / p["name"]
    path.mkdir(parents=True, exist_ok=True)
    dest = root / "godot/jsbsim_root/aircraft" / p["name"]
    dest.mkdir(parents=True, exist_ok=True)
    if mode in ("mesh", "both"):
        mesh_builder.generate(p, path)
        viewer.generate(path, p, m)
        for asset in (p["name"] + ".glb", "hinges.json"):
            shutil.copy2(path / asset, dest / asset)
    if mode == "mesh":
        return path
    a = aero.sweep(p, m, speed)
    for name, data in [("mass", m), ("coefficients", dict(speed=speed, **a))]:
        (path / (name + ".json")).write_text(
            json.dumps(data, indent=2, allow_nan=False)
        )
    (path / "Engines").mkdir(exist_ok=True)
    jsbsim_writer.generate(p, m, a, path)
    shutil.copytree(path / "Engines", dest / "Engines", dirs_exist_ok=True)
    for f in path.glob("*.xml"):
        shutil.copy2(f, dest)
    report.report(path, p, m, a, speed)
    shutil.copy2(path / "performance.json", dest / "performance.json")
    return path


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("plane")
    cli.add_argument("--mode", choices=["mesh", "aero", "both"], default="both")
    cli.add_argument("--speed", type=float, default=14.0)
    cli.add_argument("--conditions", type=Path, default=ROOT / "planes/conditions.yaml")
    cli.add_argument(
        "--fly",
        nargs="+",
        choices=["all", "takeoff", "landing", "cruise", "loop", "barrel_roll"],
    )
    args = cli.parse_args()
    if args.mode == "mesh" and args.fly:
        cli.error("--fly requires aero or both")
    path = build(args.plane, args.speed, mode=args.mode)
    print(path)
    if args.fly:
        configs = yaml.safe_load(args.conditions.read_text())
        results = flight.suite(
            path, configs, list(configs) if "all" in args.fly else args.fly
        )
        print(json.dumps(results, indent=2))
        if not all(x["passed"] for x in results.values()):
            raise SystemExit(1)
