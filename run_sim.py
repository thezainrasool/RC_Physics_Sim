"""Single-process supervisor for the Python FDM host and Godot client."""

import argparse
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent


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
            str(p) for p in ROOT.glob("Godot*exe") if "console" not in p.name
        )
    return next((shutil.which(c) for c in choices if shutil.which(c)), None)


def main():
    try:
        from udp_bridge.sim_server import CASES, available
    except ImportError as exc:
        sys.exit(
            f"{exc}\nInstall the runtime with python -m pip install -r requirements-runtime.txt"
        )
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--aircraft", choices=available(), default="aeroscout_s2")
    parser.add_argument("--case", choices=["manual", *CASES], default="manual")
    presets=["calm","breeze","crosswind","gusty","high"]
    parser.add_argument("--weather",choices=presets,default="calm")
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
    args = parser.parse_args()
    if args.mouse_test and (args.smoke or args.verify_demos or args.aircraft != "aeroscout_s2"):
        parser.error("--mouse-test runs separately with the AeroScout")

    if args.verify_demos and (args.smoke or args.aircraft != "aeroscout_s2"):
        parser.error(
            "--verify-demos requires the AeroScout and runs separately from --smoke"
        )
    testing = args.smoke or args.verify_demos or args.mouse_test
    if testing and args.weather!="calm":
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
        [sys.executable, "-u", "udp_bridge/sim_server.py", "--aircraft", args.aircraft],
        cwd=ROOT,
        stdout=subprocess.PIPE,
        text=True,
        env=env,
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
        if testing:
            cmd += ["--audio-driver", "Dummy"]
        cmd += ["--", "--aircraft=" + args.aircraft, "--case=" + args.case]
        cmd.append("--preset="+str(presets.index(args.weather)))
        if args.mouse_test:
            cmd.append("--mouse-test")
        if args.smoke:
            cmd.append("--smoke")
        if args.verify_demos:
            cmd.append("--verify-demos")
        client = subprocess.Popen(cmd, cwd=ROOT, env=env)
        start = time.monotonic()
        while client.poll() is None:
            if host.poll() is not None:
                sys.exit("The flight model exited unexpectedly.")
            if testing and time.monotonic() - start > (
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
