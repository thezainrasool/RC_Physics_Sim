import aerosandbox as asb
import numpy as np
import vlm
from geometry import BODY_PROFILE, airfoil, station
from schema import surfaces

# Attached-flow range (deg) where the coupled VLM supplies lifting-surface
# CL and Cm. Smoothstep hand-off to the sectional model ends at the upper bound.
LINEAR_CORE_DEG = (4.0, 10.0)


def airplane(p, m, controls=None):
    wings = []
    for k, c in surfaces.items():
        w = p[k]
        d = w[c]
        lo, hi = d.get("span_start", 0), d.get("span_end", 1)
        sections = []
        foil = airfoil(w["airfoil"])
        if foil.coordinates is None:
            raise ValueError("Unreadable airfoil " + w["airfoil"])
        for u in sorted({0, lo, hi, 1}):
            le, ch, t = station(w, u)
            surf = asb.ControlSurface(
                name=c,
                symmetric=k != "wing",
                hinge_point=1 - d["chord_frac"],
                deflection=(controls or {}).get(c, 0),
            )
            sections.append(
                asb.WingXSec(
                    xyz_le=le,
                    chord=ch,
                    twist=t,
                    airfoil=foil,
                    control_surfaces=[surf] if lo <= u < hi else [],
                )
            )
        wings.append(asb.Wing(name=k, symmetric=k != "vtail", xsecs=sections))
    f = p["fuselage"]
    body = asb.Fuselage(
        xsecs=[
            asb.FuselageXSec(
                xyz_c=np.array(f["nose_position"]) + [u * f["length"], 0, 0],
                width=r * f["max_width"],
                height=r * f["max_height"],
            )
            for u, r in BODY_PROFILE
        ]
    )
    return asb.Airplane(
        name=p["name"],
        xyz_ref=m["cg"],
        wings=wings,
        fuselages=[body],
        s_ref=m["area"],
        c_ref=m["mac"],
        b_ref=m["span"],
    )


def evaluate(plane, **kw):
    op = asb.OperatingPoint(**kw)
    result = asb.AeroBuildup(airplane=plane, op_point=op, model_size="large").run()
    return {k: np.atleast_1d(result[k]) for k in ("CL", "CD", "Cm", "CY", "Cl", "Cn")}


def sweep(p, m, v):
    plane = airplane(p, m)
    a = np.unique(np.r_[np.arange(-90, 91, 5), np.arange(-20, 25.1, 0.5)])
    b = np.arange(-20.0, 21)
    settings = p["analysis"]
    grid = settings["spanwise"], settings["chordwise"]
    coupled = vlm.solve(plane, v, *grid, wake=settings["wake_core_mac"])
    isolated = vlm.solve(plane, v, *grid, wake=None)
    # Add the *increment* caused by the other surfaces. Section viscosity,
    # baseline moments and fuselage remain AeroBuildup's. Saturate the
    # interference correction outside the linear range before the stall blend.
    speeds = np.unique(np.r_[settings["speeds_mps"], v])
    idx = int(np.searchsorted(speeds, v))
    result = evaluate(
        plane, velocity=np.repeat(speeds, len(a)), alpha=np.tile(a, len(speeds))
    )
    rad = np.radians(a)
    t = np.clip((abs(a) - 15) / 5, 0, 1)
    blend = t * t * (3 - 2 * t)
    # v0.7.1: in attached flow, lifting-surface CL and Cm come from the coupled
    # VLM (3D slope, downwash). Strip NeuralFoil sections at Ncrit 9 carry a
    # low-Re laminar-bubble kink near zero local alpha (2D slope up to ~1.8x
    # 2*pi on thin tails), which inflated whole-aircraft pitch stiffness
    # (29.8% vs 16.7% MAC on the Rascal). The fuselage increment stays
    # AeroBuildup's. Hand back to the sectional model before stall.
    lo, hi = LINEAR_CORE_DEG
    u = np.clip((abs(a) - lo) / (hi - lo), 0, 1)
    core = 1 - u * u * (3 - 2 * u)
    bare = airplane(p, m)
    bare.fuselages = []
    no_body = evaluate(
        bare, velocity=np.repeat(speeds, len(a)), alpha=np.tile(a, len(speeds))
    )
    tables = {}
    sectional_cl = blended_cl = None
    for key, plate in dict(
        CL=np.sin(2 * rad),
        CD=2 * np.sin(rad) ** 2,
        Cm=-2 * (0.5 - m["fraction_mac"]) * np.sin(rad),
    ).items():
        y = result[key].reshape(len(speeds), -1)
        if key != "CD":
            body = y - no_body[key].reshape(len(speeds), -1)
            offset, slope = [
                coupled[key + "_" + q] - isolated[key + "_" + q]
                for q in ["zero", "alpha"]
            ]
            y = y + offset + slope * 0.2 * np.tanh(rad / 0.2)
            linear = coupled[key + "_zero"] + coupled[key + "_alpha"] * rad + body
            if key == "CL":
                sectional_cl = y
            y = core * linear + (1 - core) * y
            if key == "CL":
                blended_cl = y
        else:
            # Keep the drag polar consistent with the replaced lift: move the
            # induced part by (CL_new^2 - CL_old^2)/(pi e AR), e = 0.8 as for yaw.
            ar = m["span"] ** 2 / m["area"]
            y = y + (blended_cl**2 - sectional_cl**2) / (np.pi * 0.8 * ar)
        tables[key] = (1 - blend) * y + blend * plate
    for key in tables:
        result[key] = tables[key][idx]
    lateral = evaluate(plane, velocity=v, beta=b)
    out = {
        "alpha": a,
        "beta": b,
        **{k: result[k] for k in ("CL", "CD", "Cm")},
        **{k: lateral[k] - lateral[k][20] for k in ("CY", "Cl", "Cn")},
    }
    for k, c in surfaces.items():
        angles = np.linspace(-1, 1, 9) * p[k][c]["max_deflection_deg"]
        out[c] = angles
        data = evaluate(
            airplane(p, m, {c: angles}), velocity=np.full(9, v, dtype=float)
        )
        for key, y in data.items():
            delta = y - y[4]
            out[key + "_" + c] = delta
            out["d" + key + "_" + c] = (delta[5] - delta[3]) / np.radians(
                angles[5] - angles[3]
            )
    # Estimate induced differential drag at the prevailing lift. Positive
    # right-down deflection adds drag on the right wing (adverse yaw).
    ar = m["span"] ** 2 / m["area"]
    out["aileron_yaw_factor"] = -2 / (np.pi * 0.8 * ar)
    out.update({k: coupled[k] for k in ("Clp", "Cmq", "Cnr")})
    out.update({"speeds_mps": speeds, **{k + "_grid": y for k, y in tables.items()}})
    for wing in plane.wings:
        for label, sec in zip(("root", "tip"), (wing.xsecs[0], wing.xsecs[-1])):
            prefix = wing.name + "_" + label + "_"
            re = sec.chord * np.array([8.0, v, 30.0]) / 1.46e-5
            al = np.arange(-20.0, 26)
            pol = sec.airfoil.get_aero_from_neuralfoil(
                alpha=np.tile(al, 3),
                Re=np.repeat(re, len(al)),
                include_360_deg_effects=False,
            )
            out[prefix + "Re"] = re
            out[prefix + "alpha"] = al
            for key in ("CL", "CD", "CM", "analysis_confidence"):
                out[prefix + key] = pol[key].reshape(3, -1)
    return dict(
        vlm=coupled,
        isolated=isolated,
        **{k: np.asarray(y).tolist() for k, y in out.items()},
    )
