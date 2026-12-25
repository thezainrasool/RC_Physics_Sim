"""v1.0 packaging manifest: every runtime file the bundle copies must exist,
and the bundled host must not import the scientific builder."""

import ast
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "packaging"))
import build_bundle  # noqa: E402

HEAVY = {"aerosandbox", "neuralfoil", "scipy", "matplotlib", "trimesh"}


def test_manifest_paths_exist():
    missing = [p for p in build_bundle.PROJECT if not (ROOT / p).exists()]
    assert not missing


def test_runtime_imports_stay_light():
    files = [ROOT / p for p in build_bundle.PROJECT if p.endswith(".py")]
    for f in files:
        tree = ast.parse(f.read_text(encoding="utf8"))
        names = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                names |= {a.name.split(".")[0] for a in node.names}
            elif isinstance(node, ast.ImportFrom) and node.module:
                names.add(node.module.split(".")[0])
        assert not names & HEAVY, (f, names & HEAVY)


def test_reference_aircraft_are_complete():
    for name in ("aeroscout_s2", "rascal"):
        d = ROOT / "godot/jsbsim_root/aircraft" / name
        for part in (name + ".xml", name + ".glb", "hinges.json", "performance.json"):
            assert (d / part).is_file()
