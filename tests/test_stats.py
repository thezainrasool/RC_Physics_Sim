"""v0.8b flight statistics: simulation-time accounting and event classes."""

import pytest

from udp_bridge.sim_server import DT, Simulation
from udp_bridge.stats import FlightStats, on_runway, outcome

ZERO = (0.0,) * 4


def run(case, steps=None, controls=ZERO):
    sim = Simulation("aeroscout_s2", case)
    n = steps or round(120 * sim.cfg["seconds"])
    for _ in range(n):
        if sim.done:
            break
        sim.advance(controls)
    return sim


def test_runway_geometry():
    assert on_runway(0, -100) and on_runway(4.4, 5)
    assert not on_runway(5, -100) and not on_runway(0, -240)


@pytest.mark.parametrize(
    "text,kind",
    [("", ""), ("Hard landing", "hard_landing"), ("Field boundary", "left_field"),
     ("Ground impact", "ground_impact"), ("Hangar", "obstacle")],
)
def test_outcome_classes(text, kind):
    assert outcome(text) == kind


def test_takeoff_statistics_use_sim_time():
    sim = run("takeoff")
    s = sim.state()["stats"]
    assert s["time"] == pytest.approx(720 * DT)
    assert 0 < s["airborne"] < s["time"]
    assert s["peak_height"] == pytest.approx(max(12.0, sim.state()["alt_m"]), abs=1.0)
    assert s["peak_speed"] >= sim.state()["speed"] - 1e-3
    assert 55 < s["distance"] < 80  # live takeoff travels about 64.8 m
    assert s["landings"] == 0 and s["event"] == ""


def test_landing_is_counted_on_the_runway():
    s = run("landing").state()["stats"]
    assert s["landings"] == 1 and s["runway_landings"] == 1
    assert s["touchdown"]["runway"] and s["touchdown"]["sink"] < 3.5
    assert s["event"] == ""


def test_hard_landing_is_classified():
    stats = FlightStats()
    stats.update(DT, 0, 0, -50, 12, True, True, 4.2, "Hard landing")
    assert stats.landings == 0 and stats.event == "hard_landing"
    assert stats.summary()["touchdown"]["sink"] == 4.2


def test_dive_into_ground_ends_with_an_event():
    sim = Simulation("aeroscout_s2", "cruise")
    sim.pilot = None  # manual takeover, as the host does on Space
    sim.case = "manual"
    for _ in range(120 * 20):
        if sim.done:
            break
        sim.advance((0.0, 1.0, 0.0, 0.6))  # full down elevator
    assert sim.done and sim.state()["stats"]["event"] in ("ground_impact", "hard_landing")


def test_new_simulation_starts_fresh():
    assert Simulation("aeroscout_s2").state()["stats"]["time"] == 0
