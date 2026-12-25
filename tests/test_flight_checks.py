"""v0.9 standard flight checks run live against the shipped AeroScout."""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "builder"))
import flight_checks  # noqa: E402


def test_hands_off_trim_holds_for_ten_seconds():
    r = flight_checks.hands_off("aeroscout_s2")
    assert r["passed"], r


def test_full_up_elevator_reaches_stall():
    r = flight_checks.full_up_stall("aeroscout_s2")
    assert r["passed"], r


def test_aileron_produces_adverse_yaw():
    r = flight_checks.adverse_yaw("rascal")
    assert r["passed"], r


def test_roll_power_matches_strip_theory():
    for name in ("aeroscout_s2", "rascal"):
        assert flight_checks.roll_power(name)["passed"]
