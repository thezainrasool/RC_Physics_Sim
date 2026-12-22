"""Run the Godot field panel against the actual UDP host."""
import os
from pathlib import Path
import subprocess
import sys

if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    host = subprocess.Popen(
        [sys.executable, "-u", "udp_bridge/sim_server.py"],
        cwd=root, stdout=subprocess.PIPE, text=True,
    )
    try:
        if not any(line.startswith("READY") for line in host.stdout):
            raise RuntimeError("Unable to start JSBSim")
        subprocess.run(
            [os.environ.get("GODOT_BIN","godot"), "--headless", "--max-fps", "60",
             "--path", "godot", "--script", "res://check_weather_link.gd"],
            cwd=root, timeout=25, check=True,
        )
    finally:
        host.terminate()
        host.wait(timeout=4)
