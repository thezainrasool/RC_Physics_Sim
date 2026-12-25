"""Independent strip-theory check of aileron power and roll rate (v0.7.1).

Compares the generated Cl_delta_a and the steady roll rate at 16 m/s against
classical estimates that use no reference-model coefficients:
  Cl_da = 2 a tau / (S b) * integral(c(y) y dy) over the aileron span
  tau from thin-airfoil theory, optionally times a plain-flap viscous factor
  p_ss = -Cl_da * delta / Clp * 2V/b
Usage: python builder/roll_check.py planes/rascal.yaml aircraft/rascal
"""

import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mass_props  # noqa: E402
import schema  # noqa: E402

VISCOUS_PLAIN_FLAP = 0.8  # typical experiment/theory ratio, unsealed RC hinge


def check(plane, folder, v=16.0):
    p = schema.load(plane)
    m = mass_props.compute(p)
    c = json.loads((Path(folder) / "coefficients.json").read_text())
    w = p["wing"]
    ail = w["aileron"]
    half = w["span"] / 2
    y = np.linspace(ail["span_start"], ail["span_end"], 400) * half
    chord = w["root_chord"] + (w["tip_chord"] - w["root_chord"]) * y / half
    th = np.arccos(2 * ail["chord_frac"] - 1)
    tau = 1 - (th - np.sin(th)) / np.pi
    a = c["vlm"]["CL_alpha"]
    ideal = 2 * a * tau / (m["area"] * m["span"]) * np.trapezoid(chord * y, y)
    delta = np.radians(ail["max_deflection_deg"])
    generated = abs(c["Cl_aileron"][0]) / delta  # secant at full deflection
    rate = lambda cl_da: np.degrees(cl_da * delta / -c["Clp"] * 2 * v / m["span"])
    out = dict(
        tau=tau,
        Cl_da_ideal=ideal,
        Cl_da_with_viscous=ideal * VISCOUS_PLAIN_FLAP,
        Cl_da_generated_secant=generated,
        Clp=c["Clp"],
        steady_roll_dps_ideal=rate(ideal),
        steady_roll_dps_viscous=rate(ideal * VISCOUS_PLAIN_FLAP),
        steady_roll_dps_generated=rate(generated),
    )
    for k, x in out.items():
        print(f"{k:28s} {x:9.4f}")
    return out


if __name__ == "__main__":
    check(*sys.argv[1:3])
