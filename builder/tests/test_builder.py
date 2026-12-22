import json

import numpy as np
import pytest
import yaml
from build_aircraft import ROOT, build
from flight import suite
from mass_props import compute
from schema import load

source = ROOT / "planes/aeroscout_s2.yaml"


def test_known_pair():
    p = load(source)
    p.pop("balance")
    p["components"] = [dict(name=str(x), mass=1, position=[x, 0, 0]) for x in (0, 2)]
    m = compute(p)
    np.testing.assert_allclose(m["cg"], [1, 0, 0])
    np.testing.assert_allclose(m["inertia"], np.diag([0, 2, 2]))


def test_balance():
    p = load(source)
    m = compute(p)
    assert m["mass"] == pytest.approx(0.788)
    assert m["fraction_mac"] == pytest.approx(0.25)
    assert min(np.linalg.eigvalsh(m["inertia"])) > 0
    p["balance"]["fraction_mac"] = 0.30
    assert compute(p)["fraction_mac"] == pytest.approx(0.30)
    p["balance"]["limits_m"] = [0, 0.01]
    with pytest.raises(ValueError, match="outside limits"):
        compute(p)


def test_invalid(tmp_path):
    p = load(source)
    p["wing"]["tip_chord"] = 0
    f = tmp_path / "bad.yaml"
    f.write_text(yaml.safe_dump(p))
    with pytest.raises(ValueError, match="tip_chord"):
        load(f)


def test_generated(tmp_path):
    d = build(source, root=tmp_path)
    a = json.loads((d / "coefficients.json").read_text())
    assert min(a["CD"]) > 0 and abs(a["CL"][-1]) < 1e-8 and a["CD"][0] == 2
    assert max(a[k] for k in ["Clp", "Cmq", "Cnr"]) < 0
    assert a["dCm_elevator"] < 0 and a["dCl_aileron"] < 0 and a["dCn_rudder"] > 0
    stats = json.loads((d / "performance.json").read_text())
    vs = (2 * 0.788 * 9.80665 / (1.225 * 0.2217375 * stats["CL_max"])) ** 0.5
    assert stats["stall_mps"] == pytest.approx(vs)
    assert a["vlm"]["panels"] == 3240
    assert f"{vs:.2f} m/s" in (d / "preflight_report.txt").read_text(encoding="utf8")
    configs = yaml.safe_load((ROOT / "planes/conditions.yaml").read_text())
    results = suite(
        tmp_path / "godot/jsbsim_root/aircraft" / d.name, configs, list(configs)
    )
    for k, v in results.items():
        assert v["passed"], (k, v)


def test_other_aircraft(tmp_path):
    p = load(source)
    p.pop("balance")
    p["name"] = "alternate"
    p["wing"]["airfoil"] = "naca0012"
    p["wing"]["span"] = 1.2
    p["landing_gear"] = {"type": "hand_launch"}
    f = tmp_path / "alternate.yaml"
    f.write_text(yaml.safe_dump(p))
    d = build(f, 12.0, tmp_path)
    assert (d / "alternate.xml").exists()
    assert json.loads((d / "mass.json").read_text())["fraction_mac"] != pytest.approx(
        0.25
    )
