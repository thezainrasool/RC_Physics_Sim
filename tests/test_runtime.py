"""Run with python -m pytest tests from the project root."""

import csv
import json
import math
import socket
import subprocess
import sys
import time

import pytest

from udp_bridge.sim_server import CASES, ROOT, Simulation, parse

ZERO = (0.0, 0.0, 0.0, 0.0)


@pytest.mark.parametrize("case", list(CASES))
def test_flight_traces(case):
    sim = Simulation("aeroscout_s2", case)
    # Each stored row is the state BEFORE that timestep's input.
    path = ROOT / "aircraft/aeroscout_s2/flights" / (case + ".csv")
    with path.open(newline="") as fp:
        for row in csv.DictReader(fp):
            s = sim.state()
            for live, record in [
                ("t", "t"),
                ("alt_m", "h"),
                ("speed", "v"),
                ("rpm", "rpm"),
                ("alpha", "alpha"),
            ]:
                assert math.isclose(
                    s[live], float(row[record]), abs_tol=1e-5, rel_tol=1e-5
                ), (case, s["step"], live)
            sim.advance(ZERO)
            assert sim.controls == pytest.approx(
                [float(row[k]) for k in ("aileron", "elevator", "rudder", "throttle")],
                abs=1e-6,
            )
    assert sim.done
    end = sim.state()
    sim.advance(ZERO)
    assert end == sim.state()


def test_parser():
    cmd = {
        "paused": False,
        "epoch": 1,
        "seq": 4,
        "case": "manual",
        "ail": -8,
        "ele": 0,
        "rud": 2,
        "thr": -1,
    }
    assert parse(json.dumps(cmd))["axes"] == (-1, 0, 1, 0)
    for bad in [
        b"\xff",
        "[]",
        "{}",
        "{",
        json.dumps(dict(cmd, thr="nan")),
        json.dumps(dict(cmd, case="oops")),
    ]:
        assert parse(bad) is None


@pytest.mark.parametrize("name", ["aeroscout_s2", "rascal"])
def test_ground_and_controls(name):
    sim = Simulation(name)
    for _ in range(120):
        sim.advance(ZERO)
    s = sim.state()
    assert s["wow"] and s["speed"] < 0.01
    sim.advance((0.3, -0.2, 0.15, 0.0))
    s = sim.state()
    assert s["ail"] > 0 > s["right"] and s["ele"] < 0 and s["rud"] != 0


def test_loss_and_reordering():
    # Dedicated port pair, independent of the interactive app.
    port = 26106
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as peer:
        peer.bind(("127.0.0.1", port - 1))
        peer.settimeout(2)
        server = subprocess.Popen(
            [
                sys.executable,
                "-u",
                "-c",
                f'from udp_bridge.sim_server import serve; serve("aeroscout_s2",{port})',
            ],
            cwd=ROOT,
            stdout=subprocess.PIPE,
            text=True,
        )
        try:
            assert any(l.startswith("READY") for l in server.stdout)

            def send(seq, epoch=1):
                packet = {
                    "seq": seq,
                    "epoch": epoch,
                    "case": "manual",
                    "ail": 0,
                    "ele": 0,
                    "rud": 0,
                    "thr": 0.2,
                    "paused": False,
                }
                peer.sendto(json.dumps(packet).encode(), ("127.0.0.1", port))

            def wait_for(predicate):
                deadline = time.monotonic() + 3
                while time.monotonic() < deadline:
                    state = json.loads(peer.recv(8192))
                    if predicate(state):
                        return state
                raise AssertionError("missing UDP state")

            send(22)
            assert wait_for(lambda s: s["step"] > 6)["seq"] == 22
            send(21, 2)
            held = wait_for(lambda s: s["stale"])
            assert held["paused"] and held["epoch"] == 1
            assert wait_for(lambda s: True)["step"] == held["step"]
            send(23)
            resumed = wait_for(lambda s: s["seq"] == 23)
            assert resumed["step"] > held["step"] and not resumed["paused"]
            send(24, 2)
            assert wait_for(lambda s: s["epoch"] == 2)["step"] < held["step"]
        finally:
            server.terminate()
            server.wait(timeout=3)
