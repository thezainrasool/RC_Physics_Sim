"""v0.7.1 regression: attached-flow pitch stiffness follows the coupled VLM.

Before v0.7.1 the sectional (NeuralFoil, Ncrit 9) low-Re kink near zero local
alpha set the near-zero static margin, e.g. 29.8% MAC on the Rascal against
16.7% from the coupled VLM. The fuselage may move it a few percent, not double it.
"""

import json
from pathlib import Path

import numpy as np
import pytest

ROOT = Path(__file__).resolve().parents[1]


@pytest.mark.parametrize("name", ["aeroscout_s2", "rascal"])
def test_near_zero_margin_tracks_vlm(name):
    c = json.loads((ROOT / "aircraft" / name / "coefficients.json").read_text())
    a = np.array(c["alpha"])
    i, j = int(np.argmin(abs(a + 1))), int(np.argmin(abs(a - 1)))
    cla = (c["CL"][j] - c["CL"][i]) / np.radians(a[j] - a[i])
    cma = (c["Cm"][j] - c["Cm"][i]) / np.radians(a[j] - a[i])
    margin = -100 * cma / cla
    assert abs(margin - c["vlm"]["margin_pct"]) < 6
    assert abs(cla / c["vlm"]["CL_alpha"] - 1) < 0.15


@pytest.mark.parametrize("name", ["aeroscout_s2", "rascal"])
def test_lift_curve_is_smooth_in_attached_flow(name):
    c = json.loads((ROOT / "aircraft" / name / "coefficients.json").read_text())
    a = np.array(c["alpha"])
    keep = (a >= -6) & (a <= 8)
    slope = np.diff(np.array(c["CL"])[keep]) / np.radians(np.diff(a[keep]))
    # No local slope may exceed the attached 3D slope by more than 25%.
    assert slope.max() < 1.25 * c["vlm"]["CL_alpha"]
