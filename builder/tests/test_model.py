import json

import numpy as np
import pytest
import trimesh
import yaml
from build_aircraft import ROOT, build
from geometry import airfoil, point
from schema import load

source = ROOT / "planes/aeroscout_s2.yaml"


def test_mesh_and_pivots(tmp_path):
    p = load(source)
    d = build(source, root=tmp_path, mode="mesh")
    assert not (d / "coefficients.json").exists()
    scene = trimesh.load_scene(d / "aeroscout_s2.glb", process=False)
    hinges = json.loads((d / "hinges.json").read_text())
    assert set(scene.graph.nodes_geometry) == {
        "wing",
        "htail",
        "vtail",
        "fuselage",
        "aileron_R",
        "aileron_L",
        "rudder",
        "elevator",
        "propeller",
    }
    assert scene.extents[1] == pytest.approx(p["wing"]["span"], abs=1e-6)
    assert scene.bounds[0, 2] == pytest.approx(-0.12, abs=1e-6)
    for key in scene.graph.nodes_geometry:
        mat, name = scene.graph[key]
        mesh = scene.geometry[name]
        assert np.isfinite(mesh.vertices).all() and mesh.volume > 0
        assert np.min(mesh.area_faces) > 0
        if key in hinges:
            np.testing.assert_allclose(mat[:3, 3], hinges[key]["origin"], atol=1e-6)
            assert np.linalg.norm(hinges[key]["axis"]) == pytest.approx(1)
    for side, label in [(-1, "aileron_L"), (1, "aileron_R")]:
        w = p["wing"]
        h = 1 - w["aileron"]["chord_frac"]
        for u, field in [(0.45, "origin"), (0.95, "end")]:
            if side < 0:
                field = "origin" if field == "end" else "end"
            expected = point(w, u, side, h, airfoil(w["airfoil"]).local_camber(h))
            np.testing.assert_allclose(hinges[label][field], expected)
    # Full disc clearance versus wing, regardless of prop phase.
    prop = scene.geometry[scene.graph["propeller"][1]]
    assert (
        prop.bounds[0, 0] + hinges["propeller"]["origin"][0]
        > scene.geometry[scene.graph["wing"][1]].bounds[1, 0]
    )


def test_dat_and_split_elevator(tmp_path):
    p = load(source)
    foil = airfoil("naca4412")
    np.savetxt(tmp_path / "test.dat", foil.coordinates, header="test foil", comments="")
    p["wing"]["airfoil"] = "test.dat"
    p["htail"]["sweep_le_deg"] = 16
    p["name"] = "custom"
    p["landing_gear"] = {"type": "hand_launch"}
    p["colors"]["accent"] = "#61c99f"
    new = tmp_path / "test.yaml"
    new.write_text(yaml.safe_dump(p))
    d = build(new, root=tmp_path)
    assert "elevator_R" in json.loads((d / "hinges.json").read_text())
    a = json.loads((d / "coefficients.json").read_text())
    assert a["wing_root_CL"][1][20] > 0.3
    assert (d / "custom.glb").stat().st_size > 0
