"""Aircraft builder backend for the in-app Design screen.

    python design_cli.py ACTION request.json result.json

ACTION is library, preview or build. The request is the same document the
browser Studio sends ({"plane": {...}, "speed": 14, "foils": {}}). Results are
written atomically so the game can poll for the file. Builds reuse designer.py,
so name rules, reference protection and staged publishing are identical.
"""

import os

os.environ["OPENBLAS_NUM_THREADS"] = "1"
import json
import shutil
import sys
import time
import traceback
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "builder"))


def write(path, data):
    tmp = Path(str(path) + ".part")
    tmp.write_text(json.dumps(data, allow_nan=False), encoding="utf8")
    tmp.replace(path)


def run(action, doc):
    import designer
    import build_aircraft
    import mass_props

    if action == "library":
        return dict(library=designer.library())
    # Reference planes may leave analysis settings to the schema defaults.
    grid = doc["plane"].setdefault("analysis", {"spanwise": 30, "chordwise": 12})
    # The game's JSON writer turns whole numbers into floats.
    for k in ("spanwise", "chordwise"):
        if k in grid:
            grid[k] = int(round(grid[k]))
    if action == "preview":
        # Geometry only, into a scratch folder the game reads the GLB from.
        name = doc["plane"]["name"]
        folder = ROOT / "designs" / ".preview" / name
        if folder.exists():
            shutil.rmtree(folder)
        folder.mkdir(parents=True)
        file, plane = designer.validate(doc, folder)
        m = mass_props.compute(plane)
        path = build_aircraft.build(file, doc["speed"], folder, "mesh")
        return dict(glb=str(path / (name + ".glb")), mass=m)
    if action == "build":
        out = designer.handle("build", doc)
        data = out["data"]
        return dict(
            name=doc["plane"]["name"],
            mass=out["m"],
            perf=data["perf"],
            notes=data["notes"],
            thrust_ratio=data["ratio"],
            top_speed=data["maximum"],
        )
    raise ValueError("Unknown action " + action)


def main():
    action, request, result = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    start = time.time()
    try:
        raw = request.read_text(encoding="utf8").strip() if request.is_file() else ""
        doc = json.loads(raw) if raw else {}
        data = dict(ok=True, **run(action, doc))
    except Exception as exc:
        traceback.print_exc()
        data = dict(ok=False, error=str(exc) or type(exc).__name__)
    data["seconds"] = round(time.time() - start, 1)
    write(result, data)


if __name__ == "__main__":
    main()
