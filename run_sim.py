"""Single-process supervisor for the Python FDM host and Godot client."""

import argparse
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
# Do not rely on Python putting the script folder on sys.path: PYTHONSAFEPATH
# or another Python's environment on the user's PC can switch that off.
sys.path.insert(0, str(ROOT))
# The standalone bundle carries its own Python; keep it isolated from any
# PYTHON* variables or user site-packages of other installs on the machine.
BUNDLED = (ROOT / "runtime" / "python").is_dir()
ISOLATE = ["-E", "-s"] if BUNDLED else []


def quiet_streams():
    """Under pythonw (the Windows .exe launcher) there is no console: send
    output to logs/last-run.log so problems can still be diagnosed."""
    if sys.stdout is not None and sys.stderr is not None:
        return None
    logs = ROOT / "logs"
    logs.mkdir(exist_ok=True)
    log = open(logs / "last-run.log", "w", encoding="utf8", buffering=1)
    sys.stdout = sys.stderr = log
    return log


def engine(explicit):
    if explicit:
        return shutil.which(explicit)
    choices = [
        "godot",
        "godot4",
        "/Applications/Godot.app/Contents/MacOS/Godot",
        str(Path.home() / "Applications/Godot.app/Contents/MacOS/Godot"),
    ]
    if sys.platform == "win32":
        choices.extend(
            str(p)
            for p in [*ROOT.glob("Godot*exe"), *ROOT.glob("runtime/godot/Godot*exe")]
            if "console" not in p.name
        )
    else:
        choices.extend(str(p) for p in ROOT.glob("runtime/godot/Godot*x86_64"))
    return next((shutil.which(c) for c in choices if shutil.which(c)), None)


def main():
    log = quiet_streams()
    try:
        from udp_bridge.sim_server import CASES, available
    except ImportError as exc:
        hints = {k: v for k, v in os.environ.items() if k.startswith("PYTHON")}
        sys.exit(
            f"{exc}\nInstall the runtime with python -m pip install -r requirements-runtime.txt"
            f"\n[python {sys.executable}; path {sys.path[:3]}; env {hints}]"
        )
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--aircraft", choices=available(), default=None,
                        help="Preselect an aircraft (default: last used, chosen in the launcher)")
    parser.add_argument("--case", choices=["manual", *CASES], default="manual")
    presets=["calm","breeze","crosswind","gusty","high"]
    parser.add_argument("--weather",choices=presets,default=None)
    parser.add_argument("--godot", default=os.getenv("GODOT_BIN"))
    parser.add_argument("--fps", type=int, default=60)
    parser.add_argument("--headless", action="store_true")
    parser.add_argument(
        "--smoke",
        action="store_true",
        help="Exercise flight, pause and reset, then exit",
    )
    parser.add_argument(
        "--verify-demos",
        action="store_true",
        help="Run every reference flight in real time",
    )
    parser.add_argument("--mouse-test", action="store_true", help="Test manual AeroScout takeoff and mouse handover")
    parser.add_argument("--record", metavar="FILE.avi", help="Render the scripted trailer (godot/showcase.gd) with sound to an AVI")
    args = parser.parse_args()
    testing = args.smoke or args.verify_demos or args.mouse_test
    if args.record and (testing or args.headless):
        parser.error("--record runs on its own, with a display")
    if testing and args.aircraft is None:
        args.aircraft = "aeroscout_s2"
    if args.mouse_test and (args.smoke or args.verify_demos or args.aircraft != "aeroscout_s2"):
        parser.error("--mouse-test runs separately with the AeroScout")

    if args.verify_demos and (args.smoke or args.aircraft != "aeroscout_s2"):
        parser.error(
            "--verify-demos requires the AeroScout and runs separately from --smoke"
        )
    if testing and args.weather not in (None, "calm"):
        parser.error("Reference checks require calm weather")
    exe = engine(args.godot)
    if not exe:
        parser.error(
            "Supply a Godot 4 executable with --godot or GODOT_BIN. See README.md."
        )
    if args.fps < 10:
        parser.error("Use --fps 10 or higher")
    if args.headless and not testing:
        parser.error("Use --headless with --smoke, --mouse-test or --verify-demos")
    env = dict(os.environ, JSBSIM_DEBUG="0", OPENBLAS_NUM_THREADS="1")
    host = subprocess.Popen(
        [sys.executable, *ISOLATE, "-u", str(ROOT / "udp_bridge" / "sim_server.py"), "--aircraft", args.aircraft or "aeroscout_s2",
         *(["--lockstep"] if args.record else [])],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=log,
        text=True,
        env=env,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    client = None
    try:
        for line in host.stdout:
            if line.startswith("READY "):
                print(line.strip(), flush=True)
                break
        else:
            return host.wait() or 1
        cmd = [exe, "--path", str(ROOT / "godot"), "--max-fps", str(args.fps)]
        if args.headless:
            cmd += ["--headless"]
        if args.record:
            cmd += ["--write-movie", str(Path(args.record).resolve()), "--fixed-fps", "30",
                    "--resolution", "1280x720", "--script", "res://showcase.gd"]
        if testing:
            cmd += ["--audio-driver", "Dummy"]
        cmd += ["--", "--case=" + args.case, "--python=" + sys.executable]
        if args.aircraft:
            cmd.append("--aircraft=" + args.aircraft)
        if args.weather:
            cmd.append("--preset="+str(presets.index(args.weather)))
        if args.mouse_test:
            cmd.append("--mouse-test")
        if args.smoke:
            cmd.append("--smoke")
        if args.verify_demos:
            cmd.append("--verify-demos")
        if args.record:
            cmd.append("--lockstep")
        client = subprocess.Popen(cmd, cwd=ROOT, env=env, stdout=log, stderr=log)
        start = time.monotonic()
        while client.poll() is None:
            if host.poll() is not None:
                sys.exit("The flight model exited unexpectedly.")
            if not args.record and testing and time.monotonic() - start > (
                110 if args.verify_demos else 45
            ):
                sys.exit("Godot test timeout.")
            time.sleep(0.1)
        return client.returncode
    except KeyboardInterrupt:
        return 130
    finally:
        for proc in (client, host):
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()


if __name__ == "__main__":
    sys.exit(main())
