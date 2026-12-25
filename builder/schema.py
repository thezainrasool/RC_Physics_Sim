import math
import re
from pathlib import Path

import yaml

surfaces = dict(wing="aileron", htail="elevator", vtail="rudder")


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def number(x):
    return type(x) in (int, float) and math.isfinite(x)


def vec(v, k):
    require(
        isinstance(v, list) and len(v) == 3 and all(map(number, v)),
        f"{k} requires 3 coordinates in m",
    )


def positive(d, *keys):
    for k in keys:
        require(number(d.get(k)) and d[k] > 0, f"{k} must be > 0")


def load(path):
    path = Path(path)
    p = yaml.safe_load(path.read_text(encoding="utf8"))
    try:
        require(re.fullmatch("[A-Za-z0-9_-]+", p["name"]), "Invalid aircraft name")
        options = p.setdefault("analysis", {})
        for k, default in [("spanwise", 30), ("chordwise", 12)]:
            value = options.setdefault(k, default)
            require(type(value) == int and value > 0, k + " must be a positive integer")
        wake = options.setdefault("wake_core_mac", 0.02)
        require(number(wake) and 0 <= wake <= 0.2, "wake_core_mac must be in [0,0.2]")
        speeds = options.setdefault("speeds_mps", [5, 7, 9, 11, 14, 18, 22, 26, 30])
        require(
            isinstance(speeds, list)
            and len(speeds) >= 2
            and all(number(x) and x > 0 for x in speeds)
            and all(a < b for a, b in zip(speeds, speeds[1:])),
            "speeds_mps must be positive and strictly increasing",
        )
        for k, c in surfaces.items():
            w = p[k]
            positive(w, "height" if k == "vtail" else "span", "root_chord", "tip_chord")
            vec(w["position_le"], k)
            for a in ["sweep_le_deg", "dihedral_deg", "incidence_deg", "twist_tip_deg"]:
                require(
                    number(w.get(a, 0)) and abs(w.get(a, 0)) < 90,
                    a + " must be between -90 and 90",
                )
            d = w[c]
            positive(d, "max_deflection_deg")
            require(
                0 < d["chord_frac"] < 1
                and 0 <= d.get("span_start", 0) < d.get("span_end", 1) <= 1,
                c + " fractions invalid",
            )
            if not re.fullmatch("naca[0-9]{4}", w["airfoil"], re.I):
                file = path.parent / w["airfoil"]
                require(
                    file.suffix.lower() == ".dat" and file.is_file(),
                    k + " needs NACA xxxx or .dat",
                )
                w["airfoil"] = str(file.resolve())
        positive(p["fuselage"], "length", "max_width", "max_height")
        vec(p["fuselage"]["nose_position"], "nose")
        positive(p["propulsion"], "motor_power_w", "prop_diameter_m", "prop_pitch_m")
        vec(p["propulsion"]["position"], "motor")
        require(
            p["propulsion"].get("layout", "tractor") in ("pusher", "tractor"),
            "layout must be tractor or pusher",
        )
        for k, color in p.get("colors", {}).items():
            require(re.fullmatch("#[0-9a-fA-F]{6}", color), k + " must be #RRGGBB")
        engine = p["propulsion"]
        require(
            engine.get("curve", "generic") in ("generic", "apc_6x4e"),
            "unknown coefficient curve",
        )
        if engine.get("curve") == "apc_6x4e":
            require(
                abs(engine["prop_diameter_m"] - 0.1524) < 1e-5
                and abs(engine["prop_pitch_m"] - 0.1016) < 1e-5,
                "APC curve requires a 6x4 prop",
            )
        if "prop_mass_kg" in engine:
            positive(engine, "prop_mass_kg")
        names = set()
        for part in p["components"]:
            positive(part, "mass")
            require(part["name"] not in names, "duplicate component")
            names.add(part["name"])
            if "size_m" in part:
                vec(part["size_m"], "size_m")
                require(
                    not part.get("distributed") and min(part["size_m"]) > 0,
                    "size_m requires positive box dimensions on a point mass",
                )
            if not part.get("distributed"):
                vec(part["position"], part["name"])
        require(names, "components required")
        if p.get("balance"):
            b = p["balance"]
            require(
                0 <= b["fraction_mac"] <= 1
                and len(b["limits_m"]) == 2
                and all(map(number, b["limits_m"])),
                "invalid balance",
            )
            require(
                any(
                    a["name"] == b["component"] and not a.get("distributed")
                    for a in p["components"]
                ),
                "balance requires point mass",
            )
        g = p["landing_gear"]
        require(
            g["type"] in ("tricycle", "taildragger", "hand_launch"),
            "unknown landing gear",
        )
        for k in ("spring_n_m", "damping_ns_m", "rolling_friction"):
            if k in g:
                positive(g, k)
        if g["type"] != "hand_launch":
            require(len(g["points"]) >= 3, "need three gear points")
            for key, v in g["points"].items():
                vec(v, key)
        return p
    except (KeyError, TypeError, AttributeError) as e:
        raise ValueError(f"Missing or malformed aircraft field {e}") from e
