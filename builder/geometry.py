"""Shared station definitions in JSBSim structural metres."""

from pathlib import Path

import aerosandbox as asb
import numpy as np

BODY_PROFILE = [
    (0, 0.02),
    (0.08, 0.75),
    (0.24, 1),
    (0.45, 0.85),
    (0.70, 0.35),
    (1, 0.06),
]


def station(w, u, side=1):
    v = "height" in w
    r = u * (w["height"] if v else w["span"] / 2)
    dx = r * np.tan(np.radians(w.get("sweep_le_deg", 0)))
    dz = r * np.tan(np.radians(w.get("dihedral_deg", 0)))
    le = np.array(w["position_le"]) + [dx, 0 if v else side * r, r if v else dz]
    return (
        le,
        w["root_chord"] * (1 - u) + w["tip_chord"] * u,
        w.get("incidence_deg", 0) + u * w.get("twist_tip_deg", 0),
    )


def airfoil(name):
    file = Path(name)
    if file.suffix.lower() == ".dat":
        foil = asb.Airfoil(name=file.stem, coordinates=str(file)).normalize()
    else:
        foil = asb.Airfoil(name.lower())
    if (
        foil.coordinates is None
        or not np.isfinite(foil.coordinates).all()
        or foil.local_thickness(0.4) <= 0
    ):
        raise ValueError("Invalid airfoil " + name)
    return foil


def point(w, u, side, x, z):
    """Map normalized chord and thickness coordinates into the section plane."""
    le, c, t = station(w, u, side)
    a = np.radians(t)
    dx = np.cos(a) * x + np.sin(a) * z
    dz = np.cos(a) * z - np.sin(a) * x
    zero = np.zeros_like(dx)
    # For the upright fin rotate the local up direction toward port.
    return le + c * np.stack(
        (dx, -dz, zero) if "height" in w else (dx, zero, dz), axis=-1
    )
