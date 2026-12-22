"""Structural coordinates in metres, x aft, y right, z up."""

import numpy as np
from geometry import BODY_PROFILE, station
from scipy.interpolate import PchipInterpolator


def reference(p):
    w = p["wing"]
    a, b, s = w["root_chord"], w["tip_chord"], w["span"]
    mac = 2 * (a * a + a * b + b * b) / (3 * (a + b))
    y = s * (a + 2 * b) / (6 * (a + b))
    le = w["position_le"][0] + y * np.tan(np.radians(w.get("sweep_le_deg", 0)))
    return dict(area=s * (a + b) / 2, span=s, mac=mac, le=le)


def shell(p):
    # Midpoint quadrature of both faces and an equivalent slender elliptical body.
    n = 48
    grid = (np.arange(n) + 0.5) / n
    for k in ("wing", "htail", "vtail"):
        w = p[k]
        for sign in [1] if k == "vtail" else [-1, 1]:
            for u in grid:
                le, c, t = station(w, u, sign)
                area = 2 * c * (w["height"] if k == "vtail" else w["span"] / 2) / n
                d = np.radians(t)
                axis = np.array([np.cos(d), 0, -np.sin(d)])
                yield area / n, le + grid[:, None] * c * axis
    f = p["fuselage"]
    length = f["length"]
    perimeter = np.pi * np.hypot(f["max_width"], f["max_height"]) / np.sqrt(2)
    # Area-weighted rings capture the tapered shell and fuselage roll inertia.
    u, r = np.asarray(BODY_PROFILE).T
    radius = np.sqrt(PchipInterpolator(u, r * r)(grid))
    angles = np.arange(24) * np.pi / 12
    ring = np.stack(
        [
            np.zeros_like(angles),
            f["max_width"] * 0.5 * np.cos(angles),
            f["max_height"] * 0.5 * np.sin(angles),
        ],
        axis=1,
    )
    for t, scale in zip(grid, radius):
        yield (
            perimeter * scale * length / (n * len(ring)),
            np.asarray(f["nose_position"]) + [length * t, 0, 0] + scale * ring,
        )


def compute(p):
    ref = reference(p)
    masses, points = [], []
    indices = {}
    for part in p["components"]:
        if part.get("distributed"):
            cells = list(shell(p))
            total = sum(a * len(x) for a, x in cells)
            for a, x in cells:
                masses.extend([part["mass"] * a / total] * len(x))
                points.extend(x)
        else:
            indices[part["name"]] = len(points)
            points.append(part["position"])
            masses.append(part["mass"])
    m, x = np.array(masses), np.array(points, float)
    bal = p.get("balance")
    if bal:
        i = indices[bal["component"]]
        target = ref["le"] + bal["fraction_mac"] * ref["mac"]
        x[i, 0] += (target * m.sum() - m @ x[:, 0]) / m[i]
        low, high = bal["limits_m"]
        if not low <= x[i, 0] <= high:
            raise ValueError(
                f"CG target requires {bal['component']} x={x[i, 0]:.4f} outside limits"
            )
    cg = np.average(x, axis=0, weights=m)
    r = x - cg
    cov = (r.T * m) @ r
    inertia = np.eye(3) * np.trace(cov) - cov
    for part in p["components"]:
        # Add the intrinsic inertia of an axis-aligned box to the centre term.
        if "size_m" in part:
            sq = np.square(part["size_m"])
            inertia += np.diag(part["mass"] * (sum(sq) - sq) / 12)
    return dict(
        **ref,
        mass=m.sum(),
        cg=cg.tolist(),
        fraction_mac=(cg[0] - ref["le"]) / ref["mac"],
        inertia=inertia.tolist(),
        positions={k: x[i].tolist() for k, i in indices.items()},
    )
