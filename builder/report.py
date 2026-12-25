"""Sea-level performance estimates interpolated from the same tables as JSBSim."""

import json

import numpy as np
from scipy.optimize import brentq, root


def performance(p, m, a, v):
    x = np.asarray(a["alpha"])
    speeds = np.array(a["speeds_mps"])
    factor = 2 * m["mass"] * 9.80665 / (1.225 * m["area"])

    def curve(key, speed):
        grid = np.asarray(a[key + "_grid"])
        return np.array([np.interp(speed, speeds, col) for col in grid.T])

    def speed_for(section):
        return brentq(
            lambda s: s * s * section(s) - factor, 0, max(100.0, 10 * np.sqrt(factor))
        )

    attached = (x >= -10) & (x <= 20)
    stall = speed_for(lambda s: max(curve("CL", s)[attached]))
    ipeak = np.argmax(np.where(attached, curve("CL", stall), -np.inf))
    # Use the positive pre-stall branch and solve lift balance at each alpha.
    candidates = []
    for i, alpha in enumerate(x):
        if -10 <= alpha <= x[ipeak] and a["CL"][i] > 0.08:
            lift = lambda s: np.interp(s, speeds, np.array(a["CL_grid"])[:, i])
            if lift(max(100.0, 10 * np.sqrt(factor))) <= 0.01:
                continue
            speed = speed_for(lift)
            candidates.append((lift(speed) / curve("CD", speed)[i], speed))
    ld, glide = max(candidates)

    def slope(key):
        return np.interp(2, x, a[key]) - np.interp(-2, x, a[key])

    margin = -slope("Cm") / slope("CL")

    def balance(z):
        alpha, elev = z

        def coeff(k):
            return np.interp(alpha, x, a[k]) + np.interp(
                elev, a["elevator"], a[k + "_elevator"]
            )

        arm = (p["propulsion"]["position"][2] - m["cg"][2]) / m["mac"]
        thrust = coeff("CD") / np.cos(np.radians(alpha))
        return [
            coeff("CL") + thrust * np.sin(np.radians(alpha)) - factor / v**2,
            coeff("Cm") - thrust * arm,
        ]

    solution = root(balance, [1, -2])
    alpha, e = solution.x
    trimmed = (
        solution.success
        and abs(alpha) < 12
        and abs(e) <= max(a["elevator"])
        and np.linalg.norm(solution.fun) < 1e-6
    )
    return dict(
        stall_mps=stall,
        alpha_peak_deg=x[ipeak],
        CL_max=curve("CL", stall)[ipeak],
        static_margin_pct=100 * margin,
        best_ld=ld,
        glide_mps=glide,
        cruise_mps=v,
        trim_alpha_deg=alpha if trimmed else None,
        trim_elevator_deg=e if trimmed else None,
    )


def report(path, p, m, a, v):
    stats = performance(p, m, a, v)
    grid = a["vlm"]
    lines = [
        p["name"] + "  |  v0.7   •   sea level, preliminary",
        f"Wing section {p['wing']['airfoil']}",
        f"Mass {m['mass']:.3f} kg   Area {m['area']:.5f} m²   MAC {m['mac']:.5f} m",
        f"CG {100 * m['fraction_mac']:.2f}% MAC, {1000 * (m['cg'][0] - p['wing']['position_le'][0]):.2f} mm aft of root LE",
        f"VLM {grid['panels']} panels ({grid['spanwise']} × {grid['chordwise']} per section)",
        f"Clp {a['Clp']:.5f}   Cmq {a['Cmq']:.5f}   Cnr {a['Cnr']:.5f}",
        f"Estimated stall {stats['stall_mps']:.2f} m/s at {stats['alpha_peak_deg']:.1f} deg, CLmax {stats['CL_max']:.3f}",
        f"Static margin near zero alpha {stats['static_margin_pct']:.1f}% MAC (VLM alone {grid['margin_pct']:.1f}%)",
        f"Best clean L/D {stats['best_ld']:.2f} at {stats['glide_mps']:.2f} m/s",
        f"Approximate trim at {v:.2f} m/s, alpha {stats['trim_alpha_deg']:.2f} deg, elevator {stats['trim_elevator_deg']:.2f} deg"
        if stats["trim_alpha_deg"] is not None
        else "No attached-flow solution at requested speed.",
        "Trim includes axial thrust offset, without checking available power.",
        "Stall and best glide use neutral controls. Post-stall forces are approximate.",
    ]
    for key in ("stall_mps", "glide_mps"):
        if not a["speeds_mps"][0] <= stats[key] <= a["speeds_mps"][-1]:
            lines.append(key + " outside speed grid. End coefficients held.")
    if stats["static_margin_pct"] < 5:
        lines.append("Warning: low or negative stability margin.")
    if stats["static_margin_pct"] > 25:
        lines.append("Large static margin. Check elevator authority.")
    if p.get("balance"):
        k = p["balance"]["component"]
        lines.append(f"Balanced {k} x = {m['positions'][k][0]:.5f} m")
    (path / "performance.json").write_text(
        json.dumps(stats, indent=2, allow_nan=False), encoding="utf8"
    )
    (path / "preflight_report.txt").write_text("\n".join(lines) + "\n", encoding="utf8")
    print(*lines, sep="\n")
