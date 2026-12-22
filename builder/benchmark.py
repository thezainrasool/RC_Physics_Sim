"""Compare a generated airframe to a separately installed Rascal reference model."""

import argparse
import json
import math
from pathlib import Path

import jsbsim
import numpy as np
from scipy.optimize import brentq, least_squares


def load(path, v=16, alpha=0):
    f = jsbsim.FGFDMExec(None)
    f.set_debug_level(0)
    f.set_aircraft_path(str(path.resolve().parent))
    if not f.load_model(path.name):
        raise ValueError(f"Cannot load {path}")
    f.set_dt(1 / 120)
    init(f, v, alpha)
    return f


def init(f, v, alpha):
    f["ic/h-agl-ft"] = 250
    f["ic/vt-fps"] = v / 0.3048
    f["ic/alpha-deg"] = alpha
    f["ic/gamma-deg"] = 0
    if not f.run_ic():
        raise RuntimeError("Initialization failed")


def metrics(path):
    f = load(path)

    def residual(z):
        v, a = z
        init(f, v, a)
        w = f["inertia/weight-lbs"]
        return [
            f["forces/fwz-aero-lbs"] / w - 1,
            f["moments/m-aero-lbsft"] / (w * f["metrics/cbarw-ft"]),
        ]

    eq = least_squares(residual, [18.0, 0.0], bounds=([5, -6], [50, 12]), gtol=1e-11)
    if not eq.success or np.linalg.norm(eq.fun) > 1.0e-5:
        raise ValueError("Trim failed")

    def lift_margin(v):
        return max(residual([v, a])[0] for a in np.arange(4, 20.01, 0.25))

    stall = brentq(lift_margin, 5, 20)
    f = load(path, 16, 0)
    f["fcs/aileron-cmd-norm"] = 1
    roll = []
    for i in range(60):
        f.run()
        roll.append(abs(math.degrees(f["velocities/p-rad_sec"])))
    return dict(
        stall_mps=stall,
        neutral_trim_mps=float(eq.x[0]) if eq.success else None,
        peak_roll_dps=max(roll),
    )


def compare(reference):
    """Sensitivity cases in temporary directories never modify built aircraft."""
    import shutil
    import xml.etree.ElementTree as ET
    from tempfile import TemporaryDirectory


    ref = metrics(reference)
    path = Path("aircraft/rascal")
    gen = metrics(path)
    results = {
        k: dict(
            reference=ref[k], generated=gen[k], error_pct=100 * (gen[k] / ref[k] - 1)
        )
        for k in ref
    }
    trials = {}
    with TemporaryDirectory() as tmp:
        d = Path(tmp) / "rascal"
        shutil.copytree(path, d)
        doc = ET.parse(d / "rascal.xml")
        # Compare only, using the reference aircraft's *loaded* inertia.
        external = load(reference)
        for key in ("ixx", "iyy", "izz", "ixy", "iyz", "ixz"):
            el = doc.find("mass_balance/" + key)
            el.set("unit", "SLUG*FT2")
            el.text = str(external["inertia/" + key + "-slugs_ft2"])
        doc.write(d / "rascal.xml")
        trials["reference_inertia"] = metrics(d)
        # ArduPilot reference has Cl_delta_a of 0.13/rad at Mach 0.
        for table in doc.findall(".//axis[@name='ROLL']//table"):
            if table.findtext("independentVar") == "fcs/right-aileron-pos-rad":
                table.find("tableData").text = "\n-0.35 0.0455\n0 0\n0.35 -0.0455\n"
        doc.write(d / "rascal.xml")
        trials["reference_inertia_and_aileron"] = metrics(d)
        # Diagnostic reproduction of the reference moment law near alpha=0.
        # Reference AERORP is 1 inch aft and about 4.61 inches below loaded CG.
        arm_x = (37.4 - external["inertia/cg-x-in"]) / 12
        arm_z = external["inertia/cg-z-in"] / 12
        c = external["metrics/cbarw-ft"]
        for table in doc.findall(".//axis[@name='PITCH']//table"):
            if len(table.findall("independentVar")) == 2:
                lines = table.findtext("tableData").strip().splitlines()
                new = [lines[0]]
                for line in lines[1:]:
                    fields = line.split()
                    a = float(fields[0])
                    cl = 0.25 + 5 * a
                    cd = 0.028 + 0.04 * cl**2
                    cm = (
                        -0.5 * a
                        + (
                            -arm_x * (cl * math.cos(a) + cd * math.sin(a))
                            + arm_z * (cl * math.sin(a) - cd * math.cos(a))
                        )
                        / c
                    )
                    w = np.clip((0.17 - abs(a)) / 0.1, 0, 1)
                    new.append(
                        fields[0]
                        + " "
                        + " ".join(str((1 - w) * float(y) + w * cm) for y in fields[1:])
                    )
                table.find("tableData").text = "\n" + "\n".join(new) + "\n"
        doc.write(d / "rascal.xml")
        trials["also_reference_pitch_law"] = metrics(d)
    print(results, trials)
    Path("validation/rascal.json").write_text(
        json.dumps(dict(raw=results, diagnostics=trials), indent=2)
    )
    return results


def prepare(folder, source):
    """Use a local copy or fetch hash-checked model files. Disable external I/O."""
    import hashlib
    import urllib.request

    files = {
        "Rascal.xml": "01e0e0962ef62c9d3a216d7214dc3355b8a8f85b4886e97b5eb558967d98f11d",
        "Engines/18x8.xml": "0689018b7621e302331bb718856ffb9951f50b75f8ea53035eb7f74ebf04ed26",
        "Engines/Zenoah_G-26A.xml": "72d265659bcab24ba7b959c98b6cd4da2b04ed134745c6201a0126b44f84d150",
    }
    base = "https://raw.githubusercontent.com/ArduPilot/ardupilot/master/Tools/autotest/aircraft/Rascal/"
    for filename, digest in files.items():
        data = (
            (source / filename).read_bytes()
            if source
            else urllib.request.urlopen(base + filename, timeout=40).read()
        )
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError("Changed reference file " + filename)
        target = folder / filename
        target.parent.mkdir(exist_ok=True, parents=True)
        target.write_bytes(data.replace(b'<input port="5505"/>', b""))


if __name__ == "__main__":
    import tempfile

    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        ref = Path(folder) / "Rascal"
        prepare(ref, args.source)
        compare(ref)
