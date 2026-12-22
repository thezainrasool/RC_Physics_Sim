from math import radians
from xml.etree import ElementTree as ET

from geometry import station
from schema import surfaces


def tag(parent, key, value=None, **attrs):
    node = ET.SubElement(parent, key, attrs)
    if value is not None:
        node.text = str(value)
    return node


def write(root, file):
    ET.indent(root)
    ET.ElementTree(root).write(file, encoding="utf-8", xml_declaration=True)


def location(parent, pos, **attrs):
    loc = tag(parent, "location", unit="M", **attrs)
    for axis, x in zip("xyz", pos):
        tag(loc, axis, x)


def engine(root, p, path):
    e = p["propulsion"]
    motor = ET.Element("electric_engine", name="electric")
    tag(motor, "power", e["motor_power_w"], unit="WATTS")
    write(motor, path / "motor.xml")
    prop = ET.Element("propeller", name="fixed-pitch")
    d = e["prop_diameter_m"]
    tag(prop, "ixx", e.get("prop_mass_kg", 0.008) * d * d / 12, unit="KG*M2")
    tag(prop, "diameter", d / 0.0254, unit="IN")
    tag(prop, "numblades", 2)
    tag(prop, "constspeed", 0)
    if e.get("curve") == "apc_6x4e":
        # Least-squares fit to APC PER3_6x4E v2022-0915, 16000 rpm.
        # Last two points extrapolate through zero thrust into windmilling.
        j = [i / 20 for i in range(17)]
        ct = [
            0.11952627
            - 0.05291011 * x
            - 0.06174048 * x**2
            - 0.21011687 * x**3
            + 0.17976624 * x**4
            for x in j
        ] + [0, -0.03]
        cp = [
            0.04958080
            + 0.02243358 * x
            + 0.04234847 * x**2
            - 0.28768069 * x**3
            + 0.16090845 * x**4
            for x in j
        ] + [0.010, 0.005]
        j += [0.82, 1.1]
    else:
        j = [x * e["prop_pitch_m"] / d for x in (0, 0.4, 0.8, 1.15, 1.6)]
        ct = [0.115, 0.09, 0.05, 0, -0.03]
        cp = [0.06, 0.058, 0.044, 0.022, 0.005]
    for name, ys in [("C_THRUST", ct), ("C_POWER", cp)]:
        table = tag(prop, "table", name=name, type="internal")
        tag(
            table,
            "tableData",
            "\n" + "\n".join(f"{x} {y}" for x, y in zip(j, ys)) + "\n",
        )
    write(prop, path / "prop.xml")
    eng = tag(tag(root, "propulsion"), "engine", file="motor")
    thr = tag(eng, "thruster", file="prop")
    location(thr, e["position"])
    ori = tag(thr, "orient", unit="DEG")
    for k in ("roll", "pitch", "yaw"):
        tag(ori, k, 0)
    tag(thr, "sense", 1)


def polar(parent, a, key):
    table = tag(parent, "table")
    tag(table, "independentVar", "aero/alpha-rad", lookup="row")
    tag(table, "independentVar", "velocities/vtrue-fps", lookup="column")
    lines = [" ".join(str(x / 0.3048) for x in a["speeds_mps"])]
    for angle, row in zip(a["alpha"], zip(*a[key + "_grid"])):
        lines.append(" ".join(map(str, [radians(angle), *row])))
    tag(table, "tableData", "\n" + "\n".join(lines) + "\n")


def effectiveness(parent):
    table = tag(parent, "table")
    tag(table, "independentVar", "aero/alpha-rad", lookup="row")
    tag(
        table,
        "tableData",
        "\n"
        + "\n".join(
            f"{radians(x)} {y}"
            for x, y in [
                (-90, 0.1),
                (-40, 0.25),
                (-20, 0.65),
                (-12, 1),
                (12, 1),
                (20, 0.65),
                (40, 0.25),
                (90, 0.1),
            ]
        )
        + "\n",
    )


def generate(p, m, a, path):
    name = p["name"]
    root = ET.Element("fdm_config", name=name, version="2.0", release="ALPHA")
    metrics = tag(root, "metrics")
    for key, field in [("wingarea", "area"), ("wingspan", "span"), ("chord", "mac")]:
        tag(metrics, key, m[field], unit="M2" if field == "area" else "M")
    for key, pos in [("AERORP", m["cg"]), ("EYEPOINT", m["cg"]), ("VRP", [0, 0, 0])]:
        location(metrics, pos, name=key)
    mass = tag(root, "mass_balance", negated_crossproduct_inertia="true")
    for i, j in [(0, 0), (1, 1), (2, 2), (0, 2), (0, 1), (1, 2)]:
        # JSBSim converts structural xy and yz signs internally for this flag.
        tag(
            mass,
            "i" + "xyz"[i] + "xyz"[j],
            m["inertia"][i][j],
            unit="KG*M2",
        )
    tag(mass, "emptywt", m["mass"], unit="KG")
    location(mass, m["cg"], name="CG")
    ground = tag(root, "ground_reactions")
    gear = p["landing_gear"]
    contacts = gear.get("points", {}) if gear["type"] != "hand_launch" else {}
    f = p["fuselage"]
    ends = {
        "front": f["nose_position"],
        "aft": [f["nose_position"][0] + f["length"], *f["nose_position"][1:]],
    }
    for side in (-1, 1):
        ends["tip" + str(side)] = station(p["wing"], 1, side)[0]
    for key, pos in [*contacts.items(), *ends.items()]:
        wheel = key in contacts
        c = tag(ground, "contact", name=key, type="BOGEY" if wheel else "STRUCTURE")
        location(c, pos)
        tag(c, "static_friction", 0.7)
        tag(c, "dynamic_friction", 0.5)
        tag(c, "rolling_friction", gear.get("rolling_friction", 0.025))
        tag(c, "spring_coeff", gear.get("spring_n_m", 500 * m["mass"]), unit="N/M")
        tag(
            c, "damping_coeff", gear.get("damping_ns_m", 16 * m["mass"]), unit="N/M/SEC"
        )
        if wheel:
            tag(c, "max_steer", 0, unit="DEG")
            tag(c, "brake_group", "NONE")
    engine(root, p, path / "Engines")
    fcs = tag(root, "flight_control", name="RC")
    tag(fcs, "property", "rc/ge-factor").set("value", "1")
    channel = tag(fcs, "channel", name="Surfaces")
    props = {}
    for k, c in surfaces.items():
        for label, scale in (
            [("left-aileron", 1), ("right-aileron", -1)] if c == "aileron" else [(c, 1)]
        ):
            g = tag(channel, "pure_gain", name="command-" + label)
            tag(g, "input", "fcs/" + c + "-cmd-norm")
            tag(g, "gain", scale * radians(p[k][c]["max_deflection_deg"]))
            props[c] = "fcs/" + label + "-pos-rad"
            tag(g, "output", props[c])
    ramp = tag(channel, "lag_filter", name="motor-spool")
    tag(ramp, "input", "fcs/throttle-cmd-norm")
    tag(ramp, "c1", 2)
    tag(ramp, "output", "fcs/spooled")
    ramp = tag(channel, "lag_filter", name="motor-response")
    tag(ramp, "input", "fcs/spooled")
    tag(ramp, "c1", 12)
    tag(ramp, "output", "fcs/throttle-pos-norm")
    aero = tag(root, "aerodynamics")
    for axis, key in zip(
        ["DRAG", "SIDE", "LIFT", "ROLL", "PITCH", "YAW"],
        ["CD", "CY", "CL", "Cl", "Cm", "Cn"],
    ):
        func = tag(tag(aero, "axis", name=axis), "function", name="aero/model/" + key)
        product = tag(func, "product")
        if key == "CD":
            tag(product, "property", "rc/ge-factor")
        for prop in ["aero/qbar-psf", "metrics/Sw-sqft"]:
            tag(product, "property", prop)
        if key in ("Cl", "Cn", "Cm"):
            tag(
                product,
                "property",
                "metrics/cbarw-ft" if key == "Cm" else "metrics/bw-ft",
            )
        total = tag(product, "sum")
        angle = "alpha" if key in ("CD", "CL", "Cm") else "beta"
        if angle == "alpha":
            polar(total, a, key)
        controls = tag(total, "product")
        effectiveness(controls)
        increments = tag(controls, "sum")
        if key == "Cn":
            yaw = tag(increments, "product")
            tag(yaw, "value", a["aileron_yaw_factor"])
            polar(yaw, a, "CL")
            table = tag(yaw, "table")
            tag(table, "independentVar", props["aileron"], lookup="row")
            tag(
                table,
                "tableData",
                "\n"
                + "\n".join(
                    f"{radians(x)} {y}" for x, y in zip(a["aileron"], a["Cl_aileron"])
                )
                + "\n",
            )
        for field, pr in [(angle, "aero/" + angle + "-rad"), *props.items()]:
            if field == angle == "alpha":
                continue
            ys = a[key if field == angle else key + "_" + field]
            if max(map(abs, ys)) < 1.0e-9:
                continue
            table = tag(total if field == angle else increments, "table")
            tag(table, "independentVar", pr, lookup="row")
            tag(
                table,
                "tableData",
                "\n"
                + "\n".join(f"{radians(x)} {y}" for x, y in zip(a[field], ys))
                + "\n",
            )
        if key in ("Cl", "Cm", "Cn"):
            rate = {"Cl": "p", "Cm": "q", "Cn": "r"}[key]
            term = tag(total, "product")
            tag(term, "value", a[key + rate])
            tag(term, "property", "aero/ci2vel" if rate == "q" else "aero/bi2vel")
            tag(term, "property", "velocities/" + rate + "-aero-rad_sec")
    write(root, path / (name + ".xml"))
