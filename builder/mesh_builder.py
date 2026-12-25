"""Procedural RC aircraft. All geometry remains in structural metres."""

import json
from pathlib import Path

import mapbox_earcut
import numpy as np
import trimesh as tm
from geometry import BODY_PROFILE, airfoil, point
from schema import surfaces
from scipy.interpolate import PchipInterpolator

DARK = "#203040"
RUBBER = "#16202B"
ALLOY = "#92A4B3"
GLASS = "#28465C"
ANGLES = np.linspace(0, 2 * np.pi, 48, endpoint=False)


def rgba(color):
    # glTF stores vertex colours in linear RGB.
    rgb = np.array(list(bytes.fromhex(color[1:]))) / 255
    return np.r_[
        np.rint(
            np.where(rgb < 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4) * 255
        ),
        255,
    ].astype(np.uint8)


def paint(mesh, color):
    mesh.visual.vertex_colors = rgba(color)
    return mesh


def loft(rings, colors):
    """Triangulate successive ordered section contours and close both ends."""
    rings = np.array(rings)
    n, k, _ = rings.shape
    i = np.arange((n - 1) * k)
    j = i + 1 - (i % k == k - 1) * k
    faces = [np.c_[i, j, i + k], np.c_[j, j + k, i + k]]
    shades = list(np.repeat(colors, k)) * 2
    for end, offset in [(0, 0), (-1, (n - 1) * k)]:
        # Project to each ring's own plane before triangulating concave sections.
        xyz = rings[end] - rings[end].mean(axis=0)
        basis = np.linalg.svd(xyz, full_matrices=False)[2][:2]
        xy = np.ascontiguousarray(xyz @ basis.T)
        ids = (
            mapbox_earcut.triangulate_float64(xy, np.array([k], dtype="uint32"))
            .reshape(-1, 3)
            .astype(int)
        )
        area = np.sum(
            xy[:, 0] * np.roll(xy[:, 1], -1) - xy[:, 1] * np.roll(xy[:, 0], -1)
        )
        if (area > 0) == (end == 0):
            ids = ids[:, ::-1]
        faces.append(ids + offset)
        shades.extend([colors[end]] * len(ids))
    mesh = tm.Trimesh(rings.reshape(-1, 3), np.vstack(faces), process=False)
    if not mesh.is_watertight or not mesh.is_winding_consistent:
        raise ValueError("Open or degenerate loft. Check airfoil and chord geometry.")
    if mesh.volume < 0:
        mesh.invert()
    # Duplicate vertices at paint boundaries and end caps for crisp transitions.
    groups = np.array(shades)
    split = np.zeros(len(groups), int)
    split[2 * len(i) :] = 1
    key = np.c_[
        mesh.faces.ravel(),
        np.repeat(np.unique(groups, return_inverse=True)[1] * 2 + split, 3),
    ]
    _, first, indices = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vertices = mesh.vertices[key[first, 0]]
    # Exclude caps from side normals to avoid visible seams on shared stations.
    side_faces = mesh.faces[: 2 * len(i)]
    n_side = tm.geometry.mean_vertex_normals(
        len(mesh.vertices), side_faces, mesh.face_normals[: len(side_faces)]
    )
    normals = n_side[key[first, 0]].copy()
    caps = key[first, 1] % 2 == 1
    normals[caps] = mesh.face_normals[first[caps] // 3]
    palette = {c: rgba(c) for c in colors}
    return tm.Trimesh(
        vertices,
        indices.reshape(-1, 3),
        vertex_normals=normals,
        vertex_colors=np.array([palette[c] for c in groups[first // 3]]),
        process=False,
    )


def oval(axis, centers, r1, r2, colors):
    a, b = [v for v in np.eye(3) if not v[axis]]
    return loft(
        [
            center + u * np.cos(ANGLES)[:, None] * a + v * np.sin(ANGLES)[:, None] * b
            for center, u, v in zip(centers, r1, r2)
        ],
        colors,
    )


def section(foil, start, end):
    # Cosine spacing resolves the leading edge. Keep a very small finite TE.
    x = start + (end - start) * (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, 45)))
    mid = foil.local_camber(x)
    half = np.maximum(foil.local_thickness(x) * 0.5, 0.00035)
    if start == 0:
        half[0] = 0
    stop = 0 if start == 0 else None
    return np.r_[x, x[:stop:-1]], np.r_[mid + half, (mid - half)[:stop:-1]]


def panel(p, key, side, primary, accent):
    w = p[key]
    foil = airfoil(w["airfoil"])
    control = w[surfaces[key]]
    start, end = control.get("span_start", 0), control.get("span_end", 1)
    hinge = 1 - control["chord_frac"]
    gap = min(0.003, hinge * 0.05, (1 - hinge) * 0.05)

    def anchor(u):
        return point(w, u, side, hinge, foil.local_camber(hinge))

    origin, tip = anchor(start), anchor(end)

    def part(lo, hi, x0, x1, moving=False):
        x, z = section(foil, x0, x1)
        marks = [0.655, 0.68, 0.705, 0.75, 0.86, 0.91]
        spans = sorted(
            set(
                np.linspace(lo, hi, 1 + max(2, int(hi * 15 - lo * 15))).tolist()
                + [s for s in marks if lo + 1e-6 < s < hi - 1e-6]
            )
        )

        def stripe(u):
            if moving:
                return accent if u > 0.86 else DARK
            if 0.655 < u < 0.68 or 0.705 < u < 0.75:
                return DARK
            if u > 0.86 or 0.68 < u < 0.705:
                return accent
            return primary

        rings = []
        for u in spans:
            body = point(w, u, side, x, z)
            if moving:
                # Use a rigid straight hinge even with interpolated washout.
                body += (
                    origin + (tip - origin) * (u - start) / (end - start) - anchor(u)
                )
            rings.append(body)
        return loft(rings, [stripe((a + b) / 2) for a, b in zip(spans, spans[1:])])

    fixed = [part(start, end, 0, hinge - gap)]
    if start > 0:
        fixed.append(part(0, start, 0, 1))
    if end < 1:
        fixed.append(part(end, 1, 0, 1))
    inset = min(0.0015, (end - start) * 0.01)
    movable = part(start + inset, end - inset, hinge + gap, 1, True)
    return fixed, movable, origin, tip


def rod(start, end, radius, color):
    return paint(
        tm.creation.cylinder(radius=radius, segment=[start, end], sections=20), color
    )


def body(p, primary, accent):
    f = p["fuselage"]
    length, width, height = [f[k] for k in ("length", "max_width", "max_height")]
    nose = np.array(f["nose_position"])
    t = np.unique(
        np.r_[
            np.linspace(0, 1, 60),
            0.0008,
            0.002,
            0.005,
            0.01,
            0.05,
            0.08,
            0.36,
            0.38,
            0.59,
            0.63,
            0.66,
        ]
    )
    u, r0 = np.array(BODY_PROFILE).T
    r = np.sqrt(PchipInterpolator(u, r0**2)(t))
    parts = [
        oval(
            0,
            nose + t[:, None] * [length, 0, 0],
            width * r / 2,
            height * r / 2,
            [
                accent
                if u < 0.05 or 0.59 <= u < 0.63
                else DARK
                if 0.63 <= u < 0.66
                else primary
                for u in t[:-1]
            ],
        )
    ]
    # Cockpit glazing and coaming.
    for shift, scale, col in [(0, 1.015, DARK), (0.002, 1, GLASS)]:
        blob = tm.creation.icosphere(subdivisions=3)
        blob.apply_scale([length * 0.105 * scale, width * 0.42 * scale, height * 0.30])
        blob.apply_translation(nose + [length * 0.185, 0, height * 0.39 + shift])
        parts.append(paint(blob, col))
    # Tail saddle connects a raised stabilizer to the slim boom.
    tail = p["htail"]
    base = np.array(tail["position_le"])
    x0 = base[0] + tail["root_chord"] * 0.25
    if nose[0] < x0 < nose[0] + length and abs(base[2] - nose[2]) > 0.01 * height:
        t = np.linspace(0, 1, 9)
        centers = np.array([x0, nose[1], nose[2]]) + t[:, None] * [
            0,
            base[1] - nose[1],
            base[2] - nose[2],
        ]
        parts.append(
            oval(
                2,
                centers,
                tail["root_chord"] * (0.25 + 0.03 * t),
                width * (0.09 + 0.02 * t),
                [primary] * 8,
            )
        )
    gear = p["landing_gear"]
    if gear["type"] != "hand_launch":
        for name, pt in gear["points"].items():
            radius = gear.get("wheel_radius_m", length * 0.036) * (
                0.84 if name in ["nose", "tail"] else 1
            )
            hub = np.array(pt) + [0, 0, radius]
            anchor = np.array([hub[0], nose[1], nose[2] - 0.22 * height])
            parts.extend(
                [
                    rod(anchor, hub, radius * 0.096, ALLOY),
                    rod(
                        hub - [0, 0.3 * radius, 0],
                        hub + [0, 0.3 * radius, 0],
                        radius * 0.55,
                        DARK,
                    ),
                ]
            )
            tire = tm.creation.torus(
                major_radius=0.78 * radius,
                minor_radius=0.22 * radius,
                major_sections=40,
                minor_sections=12,
            )
            tire.apply_transform(
                tm.transformations.rotation_matrix(np.pi / 2, [1, 0, 0])
            )
            tire.apply_translation(hub)
            parts.append(paint(tire, RUBBER))
            for direction in [-1, 1]:
                axis = np.array([0, direction * radius, 0])
                parts.extend(
                    [
                        rod(
                            hub + axis * 0.30, hub + axis * 0.32, radius * 0.42, primary
                        ),
                        rod(
                            hub + axis * 0.32, hub + axis * 0.35, radius * 0.17, accent
                        ),
                    ]
                )
    e = p["propulsion"]
    pivot = np.array(e["position"])
    rad = e["prop_diameter_m"] / 2
    sign = 1 if e.get("layout") == "pusher" else -1
    shaft = np.array([sign * rad, 0, 0])
    mount = pivot - 0.54 * shaft
    parts.extend(
        [
            rod(mount, pivot - 0.12 * shaft, 0.18 * rad, DARK),
            rod(pivot - 0.12 * shaft, pivot, 0.067 * rad, ALLOY),
        ]
    )
    if sign == 1:
        center = mount - 0.27 * shaft
        support = np.linspace(0, 1, 10)
        centers = np.array([center[0], nose[1], nose[2]]) + support[:, None] * [
            0,
            pivot[1] - nose[1],
            pivot[2] - nose[2],
        ]
        if abs(pivot[2] - nose[2]) > 0.02 * height:
            parts.append(
                oval(
                    2,
                    centers,
                    rad * (0.68 - 0.29 * support),
                    rad * (0.22 - 0.07 * support),
                    [primary] * 9,
                )
            )
        s = np.linspace(-1, 1, 28)
        profile = 0.235 * rad * np.sqrt(1 - 0.99 * s * s)
        parts.append(
            oval(
                0,
                mount + (s[:, None] - 0.37) * 0.50 * shaft,
                profile,
                profile,
                [accent if u > 0.2 else primary for u in s[:-1]],
            )
        )
    return parts


def propeller(e, accent):
    radius = e["prop_diameter_m"] / 2
    sign = 1 if e.get("layout") == "pusher" else -1
    pivot = np.array(e["position"])
    parts = []
    for direction in [-1, 1]:
        rings = []
        t = np.linspace(0.07, 1, 30)
        for u in t:
            twist = np.arctan2(e["prop_pitch_m"], 2 * np.pi * radius * u)
            chord = 0.12 * np.sin(np.pi * (u * 0.82 + 0.10)) ** 0.65
            v = chord * np.cos(ANGLES)
            h = 0.014 * np.sin(ANGLES)
            rings.append(
                pivot
                + radius
                * np.c_[
                    v * np.sin(twist) + h * np.cos(twist),
                    direction * np.full_like(v, u),
                    direction * (v * np.cos(twist) - h * np.sin(twist)),
                ]
            )
        parts.append(loft(rings, [accent if u > 0.86 else RUBBER for u in t[:-1]]))
    t = np.linspace(0, 1, 18)
    r = 0.135 * radius * np.sqrt(1 - 0.997 * t**2)
    parts.append(
        oval(
            0,
            pivot + radius * (0.27 * t[:, None] - 0.055) * [sign, 0, 0],
            r,
            r,
            [DARK] * 17,
        )
    )
    for blade in parts[:2]:
        blade.apply_transform(
            tm.transformations.rotation_matrix(0.58, [1, 0, 0], point=pivot)
        )
    return parts


def materials(tree):
    tree["materials"] = [
        {
            "name": "Satin paint",
            "pbrMetallicRoughness": {"metallicFactor": 0.03, "roughnessFactor": 0.55},
        }
    ]
    for mesh in tree["meshes"]:
        for prim in mesh["primitives"]:
            prim["material"] = 0


def generate(p, path):
    scene = tm.Scene(base_frame="aircraft")
    hinges = {}
    colors = p.get("colors", {})
    primary = colors.get("primary", "#EEEEEE")
    accent = colors.get("accent", "#ED5826")

    def add(name, parts, origin=None, tip=None, prop=None, limit=None):
        mesh = tm.util.concatenate(parts)
        trans = np.eye(4)
        if origin is not None:
            axis = tip - origin
            axis /= np.linalg.norm(axis)
            trans[:3, 3] = origin
            mesh.apply_translation(-origin)
            hinges[name] = dict(
                origin=origin.tolist(),
                axis=axis.tolist(),
                end=tip.tolist(),
                property=prop,
                max_deg=limit,
            )
        scene.add_geometry(
            mesh,
            node_name=name,
            geom_name=name,
            transform=trans,
            metadata=hinges.get(name),
        )

    add("fuselage", body(p, primary, accent))
    for key, c in surfaces.items():
        fixed = []
        movable = []
        limit = p[key][c]["max_deflection_deg"]
        for side in [1] if key == "vtail" else [-1, 1]:
            pieces, part, origin, tip = panel(p, key, side, primary, accent)
            fixed += pieces
            if side < 0:
                origin, tip = tip, origin
            if key == "wing":
                left = side < 0
                add(
                    "aileron_L" if left else "aileron_R",
                    [part],
                    origin,
                    tip,
                    "fcs/" + ("left" if left else "right") + "-aileron-pos-rad",
                    limit,
                )
            else:
                movable.append((part, origin, tip))
        add(key, fixed)
        if not movable:
            continue
        prop = "fcs/" + c + "-pos-rad"
        if (
            key == "htail"
            and np.linalg.norm((movable[0][1] - movable[0][2])[[0, 2]]) > 1e-5
        ):
            # A swept hinge cannot rotate rigidly as one piece.
            for name, (part, a, b) in zip(("elevator", "elevator_R"), movable):
                add(name, [part], a, b, prop, limit)
        else:
            add(
                c,
                [item[0] for item in movable],
                movable[0][1],
                movable[-1][2],
                prop,
                limit,
            )
    e = p["propulsion"]
    center = np.array(e["position"], float)
    add(
        "propeller",
        propeller(e, accent),
        center,
        center + [-0.03, 0, 0],
        "propulsion/engine[0]/propeller-rpm",
        360,
    )
    path = Path(path)
    path.mkdir(exist_ok=True, parents=True)
    (path / (p["name"] + ".glb")).write_bytes(
        tm.exchange.gltf.export_glb(
            scene, include_normals=True, tree_postprocessor=materials
        )
    )
    (path / "hinges.json").write_text(json.dumps(hinges, indent=2), encoding="utf8")
    return scene
