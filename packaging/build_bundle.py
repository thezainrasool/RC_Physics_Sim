"""Standalone runtime bundle (no Python or Godot needed on the target).

Layout, for one target platform:
  RC Flight Simulator.exe   Windows launcher with icon (packaging/launcher), or
  rc-flight-sim.sh          on Linux
  README-FIRST.txt
  app/runtime/python/       relocatable CPython 3.12 (python-build-standalone)
                            + runtime wheels (jsbsim, numpy, PyYAML, pygame-ce)
  app/runtime/godot/        official Godot 4.8 binary
  app/...                   run_sim.py, udp_bridge/, builder/flight.py,
                            planes/conditions.yaml, godot/ (scene, scripts,
                            the two reference aircraft)

The scientific builder (AeroSandbox, NeuralFoil, Studio) is NOT included: it
roughly doubles the size and is only needed to design new aircraft. Use the
full source install for that. Aircraft built there can be copied into
godot/jsbsim_root/aircraft/ of an installed bundle.

Cross-building works from Linux: wheels are fetched with pip's --platform.
Usage: python packaging/build_bundle.py --target windows|linux [--out dist]
"""

import argparse
import hashlib
import os
import shutil
import stat
import subprocess
import sys
import tarfile
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "packaging" / ".cache"
VERSION = "1.3.0"
PY = "3.12.8+20241206"
PYTHON = "https://github.com/astral-sh/python-build-standalone/releases/download/{tag}/cpython-{py}-{triple}-install_only.tar.gz"
GODOT = "https://github.com/godotengine/godot/releases/download/4.8-stable/{name}.zip"
TARGETS = {
    "windows": dict(
        triple="x86_64-pc-windows-msvc",
        platform=["win_amd64"],
        godot="Godot_v4.8-stable_win64.exe",
        site="Lib/site-packages",
        python="python.exe",
    ),
    "linux": dict(
        triple="x86_64-unknown-linux-gnu",
        platform=["manylinux_2_28_x86_64", "manylinux_2_17_x86_64", "manylinux2014_x86_64"],
        godot="Godot_v4.8-stable_linux.x86_64",
        site="lib/python3.12/site-packages",
        python="bin/python3",
    ),
}
PROJECT = [
    "run_sim.py",
    "requirements-runtime.txt",
    "requirements-builder.txt",
    "design_cli.py",
    "designer.py",
    "planes/aeroscout_s2.yaml",
    "planes/rascal.yaml",
    "README.md",
    "docs/CONTROLS.md",
    "docs/FLYING-FIELD.md",
    "docs/Xbox-layout.png",
    "docs/Mouse-controls.png",
    "planes/conditions.yaml",
    "builder/build_aircraft.py",
    "builder/schema.py",
    "builder/geometry.py",
    "builder/mass_props.py",
    "builder/aero.py",
    "builder/vlm.py",
    "builder/jsbsim_writer.py",
    "builder/mesh_builder.py",
    "builder/viewer.py",
    "builder/report.py",
    "builder/flight.py",
    "udp_bridge/conditions.py",
    "udp_bridge/joysticks.py",
    "udp_bridge/sim_server.py",
    "udp_bridge/stats.py",
    "udp_bridge/battery.py",
    "godot/project.godot",
    "godot/icon.png",
    "godot/fonts",
    "godot/showcase.gd",
    "godot/field.json",
    "godot/plane_visual.gd",
    "godot/scenes",
    "godot/scripts",
    "godot/jsbsim_root/aircraft/aeroscout_s2",
    "godot/jsbsim_root/aircraft/rascal",
]


def fetch(url):
    CACHE.mkdir(parents=True, exist_ok=True)
    target = CACHE / url.rsplit("/", 1)[1]
    if not target.exists():
        print("download", url, flush=True)
        tmp = target.with_suffix(".part")
        with urllib.request.urlopen(url, timeout=120) as r, open(tmp, "wb") as f:
            shutil.copyfileobj(r, f, 1 << 20)
        tmp.rename(target)
    return target


def copy_project(dest):
    for rel in PROJECT:
        src = ROOT / rel
        if not src.exists():
            raise FileNotFoundError(rel)
        out = dest / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        if src.is_dir():
            shutil.copytree(src, out, dirs_exist_ok=True,
                            ignore=shutil.ignore_patterns("*.import", "__pycache__", "inspect.html", "*.pdf"))
        else:
            shutil.copy2(src, out)


# The builder uses CasADi's core and interpolant plugins (AeroSandbox's numpy
# layer). Optimisation solvers (IPOPT, HiGHS, Bonmin, ...) are never loaded.
SOLVERS = ("graphmodel_onnx", "ipopt", "highs", "bonmin", "cbc", "clp", "cgl",
           "coin", "osi", "alpaqa", "uno", "spral", "fatrop", "hpipm", "blasfeo",
           "lacemodelica", "osqp", "qpoases", "sleqp", "daqp", "proxqp", "superscs",
           "sundials", "mumps", "metis", "hsl", "knitro", "snopt", "worhp", "gurobi",
           "cplex", "trlib", "madnlp", "libfmi", "tinyxml", "zip", "ampl")


def prune_casadi(folder, target):
    if not folder.is_dir():
        return
    for f in list(folder.iterdir()):
        n = f.name.lower()
        if f.is_dir():
            if n in ("include", "cmake", "pkgconfig", "lib") or n.startswith("matlab"):
                shutil.rmtree(f, ignore_errors=True)
            continue
        if n.endswith(".a") or n.endswith(".lib"):
            f.unlink()
            continue
        # Core, small plugins (interpolants, linear solvers, integrators) and
        # runtimes stay; optimisation solvers and their plugins go.
        if any(k in n for k in SOLVERS):
            f.unlink()


def build(target, out):
    t = TARGETS[target]
    name = f"RC-Flight-Simulator-{VERSION}-{target}"
    dest = out / name
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    root = dest
    dest = root / "app"
    dest.mkdir()
    # Python runtime.
    archive = fetch(PYTHON.format(tag=PY.split("+")[1], py=PY, triple=t["triple"]))
    with tarfile.open(archive) as tar:
        tar.extractall(dest / "runtime", filter="data")
    pydir = dest / "runtime" / "python"
    site = pydir / t["site"]
    subprocess.run(
        [sys.executable, "-m", "pip", "install", "--quiet", "--no-compile",
         "--target", str(site), *[x for p in t["platform"] for x in ("--platform", p)],
         "--python-version", "3.12",
         "--implementation", "cp", "--only-binary=:all:",
         "-r", str(ROOT / "requirements-runtime.txt"),
         "-r", str(ROOT / "requirements-builder.txt")],
        check=True,
    )
    # Trim the runtime: tests, docs and idle-only parts of the stdlib.
    for junk in ["include", "share"]:
        shutil.rmtree(pydir / junk, ignore_errors=True)
    lib = pydir / ("Lib" if target == "windows" else "lib/python3.12")
    for sub in ["test", "idlelib", "tkinter", "turtledemo", "ensurepip", "lib2to3", "pydoc_data"]:
        shutil.rmtree(lib / sub, ignore_errors=True)
    shutil.rmtree(site / "pip", ignore_errors=True)
    for extra in list((pydir / "lib").glob("tcl*")) + list((pydir / "lib").glob("tk*")) + list((pydir / "lib").glob("itcl*")) + [pydir / "tcl"]:
        shutil.rmtree(extra, ignore_errors=True)
    for pdb in pydir.rglob("*.pdb"):
        pdb.unlink()
    if target == "linux" and shutil.which("strip"):
        # python-build-standalone keeps debug symbols in libpython (about 200 MB).
        for so in [*pydir.glob("lib/libpython*.so*"), pydir / "bin" / "python3.12"]:
            if so.is_file() and not so.is_symlink():
                subprocess.run(["strip", "--strip-unneeded", str(so)], check=False)
    prune_casadi(site / "casadi", target)
    for tests in site.rglob("tests"):
        if tests.is_dir():
            shutil.rmtree(tests, ignore_errors=True)
    # Godot runtime.
    godot_dir = dest / "runtime" / "godot"
    godot_dir.mkdir(parents=True)
    with zipfile.ZipFile(fetch(GODOT.format(name=t["godot"]))) as z:
        z.extract(t["godot"], godot_dir)
    exe = godot_dir / t["godot"]
    exe.chmod(exe.stat().st_mode | stat.S_IEXEC)
    copy_project(dest)
    # Launchers.
    if target == "windows":
        launcher = ROOT / "packaging" / "launcher" / "RC Flight Simulator.exe"
        if shutil.which("x86_64-w64-mingw32-gcc"):
            subprocess.run(["sh", str(ROOT / "packaging" / "launcher" / "build.sh")], check=True)
        shutil.copy2(launcher, root / "RC Flight Simulator.exe")
        # Console fallback for troubleshooting: shows Python and Godot output.
        (dest / "Start with console (troubleshooting).cmd").write_text(
            '@echo off\r\ncd /d "%~dp0"\r\n'
            'set "PYTHONNOUSERSITE=1"\r\n'
            '"%~dp0runtime\\python\\python.exe" -E -s "%~dp0run_sim.py" %*\r\n'
            'pause\r\n'
        )
    else:
        sh = root / "rc-flight-sim.sh"
        sh.write_text(
            '#!/bin/sh\ncd "$(dirname "$0")/app"\nexport PYTHONNOUSERSITE=1\n'
            f'export GODOT_BIN="$PWD/runtime/godot/{t["godot"]}"\n'
            'exec ./runtime/python/bin/python3 -E -s run_sim.py "$@"\n'
        )
        sh.chmod(0o755)
    (dest / "VERSION.txt").write_text(f"RC Flight Simulator {VERSION} ({target})\n")
    shutil.copy2(ROOT / "packaging" / "BUNDLE-README.txt", root / "README-FIRST.txt")
    shutil.copy2(ROOT / "packaging" / "THIRD-PARTY.txt", dest / "THIRD-PARTY.txt")
    dest = root
    size = sum(f.stat().st_size for f in dest.rglob("*") if f.is_file())
    zpath = out / (name + ".zip")
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted(dest.rglob("*")):
            info = zipfile.ZipInfo.from_file(f, f.relative_to(out))
            if f.is_file():
                info.compress_type = zipfile.ZIP_DEFLATED
                if os.access(f, os.X_OK) and f.suffix not in (".dll", ".pyd", ".exe"):
                    info.external_attr = 0o755 << 16
                z.writestr(info, f.read_bytes())
    digest = hashlib.sha256(zpath.read_bytes()).hexdigest()
    print(f"{name}: unpacked {size/1e6:.0f} MB, zip {zpath.stat().st_size/1e6:.0f} MB, sha256 {digest}")
    return dest, zpath


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    cli.add_argument("--target", choices=TARGETS, required=True)
    cli.add_argument("--out", type=Path, default=ROOT / "dist")
    a = cli.parse_args()
    build(a.target, a.out.resolve())
