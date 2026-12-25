"""Local RC aircraft designer. Only the current browser session can submit builds."""

import os

os.environ["OPENBLAS_NUM_THREADS"] = "1"
from pathlib import Path
import json, re, secrets, shutil, subprocess, sys, tempfile, threading, webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from xml.etree import ElementTree as ET
import yaml
import numpy as np

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "builder"))
import build_aircraft, schema, mass_props
from run_sim import engine

TOKEN = secrets.token_hex(24)
LOCK = threading.Lock()
REF = ("aeroscout_s2", "rascal")
child = None


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def library():
    designs = ROOT / "designs"
    return {
        **{
            name: dict(
                plane=yaml.safe_load((ROOT / "planes" / (name + ".yaml")).read_text()),
                speed=14,
                foils={},
            )
            for name in REF
        },
        **{f.stem: read(f) for f in sorted(designs.glob("studio_*.json"))},
    }


def estimates(path, p, m, a):
    # Solve P = Cp rho n³ D⁵ at each advance ratio. Find the last
    # pre-stall level-flight thrust/drag crossing using endpoint coefficients beyond the speed grid.
    prop = ET.parse(path / "Engines/prop.xml")

    def series(key):
        return (
            np.fromstring(prop.find(f'table[@name="{key}"]/tableData').text, sep=" ")
            .reshape(-1, 2)
            .T
        )

    j, ct = series("C_THRUST")
    _, cp = series("C_POWER")
    e = p["propulsion"]
    d = e["prop_diameter_m"]
    n = (e["motor_power_w"] / (cp * 1.225 * d**5)) ** (1 / 3)
    t = ct * 1.225 * n * n * d**4
    w = m["mass"] * 9.80665
    speeds = a["speeds_mps"]
    xs = np.asarray(a["alpha"])
    mask = (xs >= -10) & (xs <= 20)
    prior = top = None
    for v in np.linspace(min(speeds), max(max(speeds), j[-1] * n[-1] * d), 401):

        def curve(k):
            return np.array(
                [np.interp(v, speeds, row) for row in np.array(a[k + "_grid"]).T]
            )[mask]

        q = 0.5 * 1.225 * v * v * m["area"]
        lifts = curve("CL")
        idx = np.where(lifts >= w / q)[0]
        if not len(idx) or not idx[0]:
            continue
        i = idx[0]
        drag = q * np.interp(w / q, lifts[i - 1 : i + 1], curve("CD")[i - 1 : i + 1])
        excess = np.interp(v, j * n * d, t) - drag
        if prior is not None and prior[1] >= 0 > excess:
            top = prior[0] + (v - prior[0]) * prior[1] / (prior[1] - excess)
        prior = (v, excess)
    return dict(thrust=t[0], ratio=t[0] / w, maximum=top)


def result(path, p, m):
    a = read(path / "coefficients.json")
    perf = read(path / "performance.json")
    warnings = []
    if perf["static_margin_pct"] <= 0:
        warnings.append("Nonpositive static margin. Review CG and tail geometry.")
    if perf["trim_alpha_deg"] is None:
        warnings.append("No trim solution at the selected speed.")
    if perf["stall_mps"] >= a["speed"]:
        warnings.append("Selected speed is at or below estimated stall.")
    if a["vlm"]["panels"] < 1000:
        warnings.append(
            "Coarse panel mesh. Check convergence before relying on results."
        )
    if p["propulsion"].get("curve", "generic") == "generic":
        warnings.append("Generic propeller curve. Verify thrust independently.")
    return dict(
        perf=perf,
        coeff=a,
        notes=warnings,
        report=(path / "preflight_report.txt").read_text(encoding="utf8"),
        **estimates(path, p, m, a),
    )


def validate(doc, folder):
    p = doc["plane"]
    name = p["name"]
    if not re.fullmatch("studio_[a-z0-9_-]{1,32}", name):
        raise ValueError("Use a new design name with letters, numbers or underscores.")
    for key in schema.surfaces:
        foil = p[key]["airfoil"]
        if foil == key + ".dat":
            raw = doc["foils"][key]
            if len(raw) > 100000:
                raise ValueError("Airfoil file too large")
            (folder / foil).write_text(raw, encoding="utf8")
        elif not re.fullmatch("naca[0-9]{4}", foil):
            raise ValueError("Choose a NACA profile or import a Selig .dat file.")
    grid = p["analysis"]
    if not (
        1 <= grid["spanwise"] <= 50
        and 1 <= grid["chordwise"] <= 24
        and grid["spanwise"] * grid["chordwise"] <= 480
    ):
        raise ValueError(
            "Use 1–50 spanwise, 1–24 chordwise and at most 480 panels per segment."
        )
    if len(grid.get("speeds_mps", [])) > 25 or not 1 <= doc["speed"] <= 100:
        raise ValueError("Check analysis speed (1–100 m/s).")
    file = folder / "plane.yaml"
    file.write_text(yaml.safe_dump(p, sort_keys=False), encoding="utf8")
    return file, schema.load(file)


def publish(folder, paths):
    moved = []
    try:
        for target in paths:
            src = folder / target.relative_to(ROOT)
            target.parent.mkdir(exist_ok=True, parents=True)
            old = folder / ("backup" + str(len(moved)))
            if target.exists():
                if not (target / ".studio").exists():
                    raise ValueError("Aircraft name in use outside Studio")
                target.rename(old)
            moved.append((target, old))
            (src / ".studio").touch()
            src.rename(target)
    except Exception:
        for target, old in reversed(moved):
            if target.exists():
                shutil.rmtree(target)
            if old.exists():
                old.rename(target)
        raise


def handle(action, doc):
    global child
    if action == "library":
        return library()
    p = doc["plane"]
    name = p["name"]
    if action == "reference" and name in REF:
        path = ROOT / "aircraft" / name
        p = library()[name]["plane"]
        m = read(path / "mass.json")
        return dict(
            m=m,
            html=(path / "inspect.html").read_text(encoding="utf8"),
            data=result(path, p, m),
        )
    if action not in ("save", "preview", "build", "fly"):
        raise ValueError("Unknown command")
    if action in ("fly", "build") and child and child.poll() is None:
        raise ValueError("Close the running simulator before rebuilding.")
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        folder = Path(tmp)
        file, plane = validate(doc, folder)
        m = mass_props.compute(plane)
        if action != "preview":
            target = ROOT / "designs" / (name + ".json")
            target.parent.mkdir(exist_ok=True)
            draft = folder / "draft.json"
            draft.write_text(json.dumps(doc, allow_nan=False), encoding="utf8")
            draft.replace(target)
        if action == "save":
            return dict(m=m)
        path = build_aircraft.build(
            file, doc["speed"], folder, "mesh" if action == "preview" else "both"
        )
        out = dict(m=m, html=(path / "inspect.html").read_text(encoding="utf8"))
        if action != "preview":
            out["data"] = result(path, p, m)
            for f in folder.glob("*.dat"):
                shutil.copy(f, path)
            shutil.copy(file, path)
            publish(
                folder,
                [ROOT / "aircraft" / name, ROOT / "godot/jsbsim_root/aircraft" / name],
            )
        if action == "fly":
            if not engine(os.getenv("GODOT_BIN")):
                raise ValueError(
                    "Built successfully. Install Godot 4 or set GODOT_BIN to fly."
                )
            child = subprocess.Popen(
                [sys.executable, str(ROOT / "run_sim.py"), "--aircraft", name], cwd=ROOT
            )
            try:
                code = child.wait(timeout=1.3)
                if code:
                    raise ValueError(
                        "Simulator failed to launch. Check the launcher window."
                    )
            except subprocess.TimeoutExpired:
                pass
        return out


class Handler(BaseHTTPRequestHandler):
    def answer(self, data, kind="application/json", status=200):
        body = data.encode("utf8")
        self.send_response(status)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def local(self):
        return self.headers.get("Host") == self.server.server_address[0] + ":" + str(
            self.server.server_port
        )

    def do_GET(self):
        if not self.local() or self.path != "/":
            return self.send_error(404)
        self.answer(
            (ROOT / "studio/index.html")
            .read_text(encoding="utf8")
            .replace("SESSION_TOKEN", TOKEN),
            "text/html",
        )

    def do_POST(self):
        if not self.local() or self.headers.get("X-Studio") != TOKEN:
            return self.send_error(403)
        try:
            n = int(self.headers["Content-Length"])
            if not 0 < n < 500000:
                raise ValueError("Invalid request size")
            doc = json.loads(self.rfile.read(n))
            with LOCK:
                output = handle(self.path[1:], doc)
            data = json.dumps(output, allow_nan=False)
        except Exception as exc:
            return self.answer(
                json.dumps(dict(error=str(exc) or type(exc).__name__)), status=400
            )
        self.answer(data)


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        url = f"http://127.0.0.1:{server.server_port}/"
        print("Flight Studio   " + url, flush=True)
        if "--no-browser" not in sys.argv:
            webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
