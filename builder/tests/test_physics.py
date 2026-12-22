"""Regression checks on the solver, flight model and independent flight probes."""

import json

import aero
import aerosandbox as asb
import mass_props
import numpy as np
import pytest
import schema
import vlm
import yaml
from benchmark import load
from build_aircraft import ROOT

source = ROOT / "planes/aeroscout_s2.yaml"
path = ROOT / "aircraft/aeroscout_s2"


def test_aerosandbox_equivalence():
    p = schema.load(source)
    m = mass_props.compute(p)
    plane = aero.airplane(p, m)
    data = vlm.solve(plane, 14, 6, 4, spacing="cosine", core=1e-8, wake=0)
    assert data["panels"] == 216
    for rate, coeff, length in [
        ("p", "Cl", "span"),
        ("q", "Cm", "mac"),
        ("r", "Cn", "span"),
    ]:
        values = []
        for sign in (-1, 1):
            op = asb.OperatingPoint(velocity=14, **{rate: sign * 0.01 * 28 / m[length]})
            values.append(
                asb.VortexLatticeMethod(
                    plane, op, spanwise_resolution=6, chordwise_resolution=4
                ).run()[coeff]
            )
        assert data[coeff + rate] == pytest.approx(
            (values[1] - values[0]) / 0.02, abs=1e-9
        )


def test_mesh_convergence():
    study = np.genfromtxt(
        ROOT / "validation/convergence.csv", delimiter=",", names=True
    )
    assert list(study["panels"]) == [216, 648, 1440, 3240, 5760]
    assert study[-2]["max_error_pct"] < 2
    assert max(study["residual"]) < 1e-9
    data = json.loads((path / "coefficients.json").read_text())
    for key in ["Clp", "Cmq", "Cnr"]:
        assert data[key] == pytest.approx(study[-2][key], abs=1e-8)


@pytest.mark.parametrize(
    "field,value",
    [
        ("spanwise", 0),
        ("chordwise", 1.5),
        ("speeds_mps", [7, 7]),
        ("wake_core_mac", -0.01),
    ],
)
def test_input(tmp_path, field, value):
    p = schema.load(source)
    p["analysis"][field] = value
    file = tmp_path / "invalid.yaml"
    file.write_text(yaml.safe_dump(p))
    with pytest.raises(ValueError, match=field):
        schema.load(file)


def test_jsbsim_interpolation():
    a = json.loads((path / "coefficients.json").read_text())
    for v in (5, 7, 10, 14, 18, 26, 35):
        f = load(path, v, 3.25)
        cl = f["forces/fwz-aero-lbs"] / (f["aero/qbar-psf"] * f["metrics/Sw-sqft"])
        static = [np.interp(3.25, a["alpha"], row) for row in a["CL_grid"]]
        assert cl == pytest.approx(np.interp(v, a["speeds_mps"], static), abs=1e-6)


def test_full_up_stall():
    f = load(path, 8, 6)
    f["fcs/elevator-cmd-norm"] = -1
    angles = []
    for _ in range(240):
        f.run()
        angles.append(f["aero/alpha-deg"])
    assert max(angles) > 20 and f["velocities/vtrue-fps"] * 0.3048 > 6


def test_adverse_yaw():
    for side in (-1, 1):
        f = load(path, 14, 0)
        f["fcs/aileron-cmd-norm"] = side * 0.3
        for _ in range(22):
            f.run()
        assert side * f["velocities/p-rad_sec"] > 0
        assert side * f["velocities/r-rad_sec"] < 0


def test_box_inertia():
    p = schema.load(source)
    p.pop("balance")
    p["components"] = [dict(name="box", position=[1, 2, 3], mass=12, size_m=[1, 2, 3])]
    np.testing.assert_allclose(mass_props.compute(p)["inertia"], np.diag([13, 10, 5]))
