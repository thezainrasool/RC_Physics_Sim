"""Memory-bounded AeroSandbox horseshoe VLM. One AIC solve for all rate perturbations."""

import aerosandbox as asb
import numpy as np
from aerosandbox.aerodynamics.aero_3D.vortex_lattice_method import (
    calculate_induced_velocity_horseshoe,
)

LEVELS = ((6, 4), (12, 6), (20, 8), (30, 12), (40, 16))


def lattice(plane, span, chord, spacing):
    blocks = []
    for w in plane.wings:
        refined = (
            w.subdivide_sections(
                ratio=span,
                spacing_function=np.linspace
                if spacing != "cosine"
                else asb.numpy.cosspace,
            )
            if span > 1
            else w
        )
        pts, faces = refined.mesh_thin_surface(
            method="quad",
            chordwise_resolution=chord,
            chordwise_spacing_function=np.linspace
            if spacing == "uniform"
            else asb.numpy.cosspace,
            add_camber=True,
        )
        blocks.append(pts[faces])
    return np.concatenate(blocks), np.repeat(
        np.arange(len(blocks)), list(map(len, blocks))
    )


def solve(plane, v, span, chord, h=0.01, spacing="uniform", core=1e-12, wake=0.02):
    panels, surface = lattice(plane, span, chord, spacing)
    fl, bl, br, fr = panels.transpose(1, 0, 2)
    n = len(fl)
    normal = np.cross(fr - bl, fl - br)
    normal /= np.linalg.norm(normal, axis=1)[:, None]
    left = 0.75 * fl + 0.25 * bl
    right = 0.75 * fr + 0.25 * br
    centers = (left + right) / 2
    coll = 0.125 * (fl + fr) + 0.375 * (bl + br)

    def chunks(x):
        # Bound memory even at 5760 panels. Wake follows structural +x.
        size = max(1, 250000 // n)
        for i in range(0, n, size):
            sl = slice(i, i + size)
            uvw = calculate_induced_velocity_horseshoe(
                *[x[sl, j, None] for j in range(3)],
                *[left[None, :, j] for j in range(3)],
                *[right[None, :, j] for j in range(3)],
                trailing_vortex_direction=np.array([1.0, 0, 0]),
                gamma=1.0,
                vortex_core_radius=core,
            )
            if wake is None:
                for component in uvw:
                    component[surface[sl, None] != surface[None, :]] = 0
            elif wake:
                # Finite trailing filaments for interactions between different surfaces.
                # Subtract the original kernel and replace with a Rosenhead core.
                # Keep bound legs and all self interactions unchanged.
                cross = surface[sl, None] != surface[None, :]
                for ends, sign in [(left, 1), (right, -1)]:
                    dx, dy, dz = [x[sl, j, None] - ends[None, :, j] for j in range(3)]
                    d2 = dy * dy + dz * dz
                    r = np.sqrt(d2 + dx * dx)
                    old = (r / (r * r + core**2)) * (r - dx) / ((r - dx) ** 2 + core**2)
                    new = (1 + dx / np.maximum(r, 1e-15)) / (
                        d2 + (plane.c_ref * wake) ** 2
                    )
                    delta = (new - old) * cross * (sign / (4 * np.pi))
                    uvw[1][:] += dz * delta
                    uvw[2][:] -= dy * delta
            yield sl, uvw

    aic = np.empty((n, n))
    for sl, uvw in chunks(coll):
        aic[sl] = sum(u * normal[sl, k, None] for k, u in enumerate(uvw))
    b, c = plane.b_ref, plane.c_ref
    ops = [
        asb.OperatingPoint(velocity=v, **{rate: s * 2 * v * h / length})
        for rate, length in zip("pqr", (b, c, b))
        for s in [-1, 1]
    ]
    ops.extend(asb.OperatingPoint(velocity=v, alpha=a) for a in [-2, 2])

    def wind(x):
        return np.array(
            [
                op.compute_freestream_velocity_geometry_axes()
                + op.compute_rotation_velocity_geometry_axes(x)
                for op in ops
            ]
        )

    rhs = -np.einsum("ijk,jk->ji", wind(coll), normal)
    gam = np.linalg.solve(aic, rhs)
    residual = np.max(abs(aic @ gam - rhs)) / v
    del aic
    velocity = wind(centers)
    for sl, uvw in chunks(centers):
        for k, u in enumerate(uvw):
            velocity[:, sl, k] += (u @ gam).T
    # Density cancels with dynamic pressure. AeroSandbox uses geometry (aft,right,up).
    force = (
        np.cross(velocity, right - left) * gam.T[:, :, None] * 2 / (v * v * plane.s_ref)
    )
    moments = np.cross(centers - plane.xyz_ref, force).sum(axis=1) / [-b, c, -b]
    damp = (moments[1:6:2] - moments[:6:2]).diagonal() / (2 * h)
    lift = [
        -ops[i].convert_axes(
            *force[i].sum(axis=0), from_axes="geometry", to_axes="wind"
        )[2]
        for i in [-2, -1]
    ]
    cla = (lift[1] - lift[0]) / np.radians(4)
    cma = (moments[-1, 1] - moments[-2, 1]) / np.radians(4)
    return dict(
        CL_zero=np.mean(lift),
        Cm_zero=np.mean(moments[-2:, 1]),
        spanwise=span,
        chordwise=chord,
        panels=n,
        Clp=damp[0],
        Cmq=damp[1],
        Cnr=damp[2],
        CL_alpha=cla,
        Cm_alpha=cma,
        margin_pct=-100 * cma / cla,
        residual=residual,
    )
