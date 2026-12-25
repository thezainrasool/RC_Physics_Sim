"""v0.9 standard flight checks on generated aircraft (calm air, fixed 120 Hz).

1. Hands-off trim: the cruise pilot settles for 8 s, then every command is
   frozen for 10 s. Height, speed and bank must stay bounded.
2. Full-up stall: from that trimmed state, idle power and full up elevator.
   Angle of attack must reach the builder's stall angle and speed must fall
   toward the estimated stall speed.
3. Adverse yaw: from trim, full right aileron. The nose must first yaw left
   (negative body yaw rate) while the aircraft rolls right.
4. Roll power: independent strip-theory comparison from roll_check.py.

Usage: python builder/flight_checks.py [aircraft ...]  (writes validation/flight-checks.json)
"""

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "builder"))

from udp_bridge.sim_server import DT, MODELS, Simulation  # noqa: E402

LIMITS = dict(height_m=3.0, speed_mps=1.5, bank_deg=10.0)


def trimmed(name):
    """Cruise pilot for 8 s, then hand over with commands frozen."""
    sim = Simulation(name, "cruise")
    for _ in range(8 * 120):
        sim.advance(None)
    frozen = sim.controls
    sim.pilot = None
    sim.case = "manual"
    return sim, frozen


def hands_off(name, seconds=10):
    sim, frozen = trimmed(name)
    s0 = sim.state()
    worst = dict(height_m=0.0, speed_mps=0.0, bank_deg=0.0)
    for _ in range(seconds * 120):
        sim.advance(frozen)
        s = sim.state()
        worst["height_m"] = max(worst["height_m"], abs(s["alt_m"] - s0["alt_m"]))
        worst["speed_mps"] = max(worst["speed_mps"], abs(s["speed"] - s0["speed"]))
        worst["bank_deg"] = max(worst["bank_deg"], abs(math.degrees(s["phi"])))
    ok = bool(all(worst[k] <= LIMITS[k] for k in LIMITS) and not sim.done)
    return dict(passed=ok, start_speed=s0["speed"], start_height=s0["alt_m"],
                commands=list(frozen), **{"worst_" + k: v for k, v in worst.items()})


def full_up_stall(name, seconds=6):
    sim, frozen = trimmed(name)
    stall_alpha = sim.stall
    peak_alpha, min_speed = -90.0, 1e9
    for _ in range(seconds * 120):
        # Elevator -1 is full nose-up in this control system.
        sim.advance((0.0, -1.0, 0.0, 0.0))
        s = sim.state()
        if s["wow"] or sim.done:
            break
        peak_alpha = max(peak_alpha, s["alpha"])
        min_speed = min(min_speed, s["speed"])
    ok = bool(peak_alpha >= stall_alpha and min_speed <= 1.25 * sim.stall_mps)
    return dict(passed=ok, peak_alpha_deg=peak_alpha, stall_alpha_deg=stall_alpha,
                min_speed_mps=min_speed, stall_estimate_mps=sim.stall_mps)


def adverse_yaw(name, window=0.3):
    sim, frozen = trimmed(name)
    yaw, roll = [], []
    for _ in range(round(window * 120)):
        sim.advance((1.0, frozen[1], frozen[2], frozen[3]))
        yaw.append(sim.f["velocities/r-rad_sec"])
        roll.append(sim.f["velocities/p-rad_sec"])
    mean_r = sum(yaw) / len(yaw)
    ok = bool(max(roll) > 0 and mean_r < 0)
    return dict(passed=ok, mean_yaw_rate_dps=math.degrees(mean_r),
                peak_roll_rate_dps=math.degrees(max(roll)))


def roll_power(name):
    import roll_check

    plane = ROOT / "planes" / (name + ".yaml")
    if not plane.exists():
        return dict(passed=None, note="no plane file in planes/")
    r = roll_check.check(plane, ROOT / "aircraft" / name)
    lo, hi = r["Cl_da_with_viscous"], r["Cl_da_ideal"]
    ok = bool(0.85 * lo <= r["Cl_da_generated_secant"] <= 1.1 * hi)
    return dict(passed=ok, **{k: float(v) for k, v in r.items()})


def run(names):
    out = {}
    for name in names:
        out[name] = dict(
            hands_off=hands_off(name),
            full_up_stall=full_up_stall(name),
            adverse_yaw=adverse_yaw(name),
            roll_power=roll_power(name),
        )
    return out


if __name__ == "__main__":
    names = sys.argv[1:] or ["aeroscout_s2", "rascal"]
    result = run(names)
    (ROOT / "validation/flight-checks.json").write_text(json.dumps(result, indent=2))
    bad = 0
    for name, checks in result.items():
        for key, r in checks.items():
            state = {True: "PASS", False: "MISS", None: "SKIP"}[r["passed"]]
            bad += r["passed"] is False
            print(state, name, key)
    sys.exit(1 if bad else 0)
