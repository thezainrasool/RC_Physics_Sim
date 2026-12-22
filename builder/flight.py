"""Scripted test pilots. All state changes after initialization come from JSBSim."""

import csv
import json
import math
from math import cos, degrees, pi, sin

import jsbsim
import numpy as np


def limit(x, n=1):
    return max(-n, min(n, x))


def wrap(x):
    return (x + pi) % (2 * pi) - pi


class Pilot:
    """Shared feedback controller for offline regression and live demonstrations."""

    def __init__(self, case, cfg):
        self.case = case
        self.cfg = cfg
        self.elevator = -0.08
        self.phase = 0
        self.recovered = False
        self.held = None
        self.prev = 0

    def sample(self, f, t):
        case, cfg = self.case, self.cfg
        v0, h0, seconds = cfg["speed"], cfg["altitude"], cfg["seconds"]
        h = f["position/h-agl-ft"] * 0.3048
        v = f["velocities/vtrue-fps"] * 0.3048
        bank = f["attitude/phi-rad"]
        pitch = f["attitude/theta-rad"]
        heading = wrap(f["attitude/psi-rad"])
        gamma = f["flight-path/gamma-rad"]
        p, q, r = [f["velocities/" + x + "-rad_sec"] for x in "pqr"]
        beta = f["aero/beta-rad"]
        alpha = f["aero/alpha-deg"]
        wow = f["gear/wow"]
        east = f["position/distance-from-start-lon-mt"]
        north = f["position/distance-from-start-lat-mt"]
        if case == "loop":
            self.phase += q / 120
        if case == "barrel_roll":
            self.phase += wrap(bank - self.prev)
        self.prev = bank
        goal = limit((h0 - h) * 0.15, 0.15)
        throttle = 0.09 + 0.1 * (v0 - v)
        roll_goal = limit(-heading, 0.4)
        if case == "takeoff":
            goal = 0.22 if v > 9 else 0
            throttle = min(0.8, t * 0.6)
        if case == "landing":
            goal = -0.13 if h > 1 else -0.025
            throttle = 0
        roll_rate = limit(4 * wrap(roll_goal - bank), 2)
        pitch_rate = limit(3 * (goal - gamma), 1.2)
        yaw_rate = 0
        if case == "loop":
            throttle = 0.65 if self.phase < pi else 0.25
            if self.phase >= 2 * pi - 0.25:
                self.recovered = True
            if t >= 1 and not self.recovered:
                pitch_rate = 2.5
                roll_rate = 0
            elif t >= 1:
                pitch_rate = limit(-4 * gamma, 1.5)
        if case == "barrel_roll":
            throttle = cfg.get("power", 0.58)
            if t < 1:
                pitch_rate = limit(3 * (cfg.get("entry", 0.24) - gamma))
            elif not self.recovered and self.phase < 2 * pi - 0.06:
                roll_rate = 2.15
                pitch_rate = cfg.get("pull", 0.84) + cfg.get("mod", 0.55) * cos(bank)
                yaw_rate = -cfg.get("yaw", 0.55) * sin(bank)
            else:
                self.recovered = True
                throttle = max(0, 0.2 + 0.1 * (v0 - v))
                roll_rate = limit(4 * (limit(-heading * 5, 0.5) - bank), 2)
                pitch_rate = limit(3 * (limit((h0 - h) * 0.045, 0.16) - gamma))
        aileron = limit(0.15 * (roll_rate - p) + 0.009)
        rudder = limit(0.35 * (yaw_rate - r) + 1.5 * beta)
        self.elevator = limit(
            self.elevator + limit(0.027 * (q - pitch_rate), 0.06), 0.52
        )
        if case == "takeoff" and v <= 9:
            self.elevator = 0
        if case == "landing" and wow:
            self.elevator = 0
        throttle = max(0, limit(throttle))
        if case == "cruise" and t >= cfg.get("hold_after", seconds):
            if self.held is None:
                self.held = (aileron, self.elevator, rudder, throttle)
            aileron, self.elevator, rudder, throttle = self.held
        return (aileron, self.elevator, rudder, throttle), {
            "h": h,
            "v": v,
            "bank": degrees(bank),
            "pitch": degrees(pitch),
            "heading": degrees(heading),
            "gamma": degrees(gamma),
            "phase": degrees(self.phase),
            "alpha": alpha,
            "beta": degrees(beta),
            "wow": wow,
            "east": east,
            "north": north,
        }


def run(path, case, cfg, debug=False):
    f = jsbsim.FGFDMExec(None)
    f.set_debug_level(0)
    f.set_aircraft_path(str(path.resolve().parent))
    if not f.load_model(path.name):
        raise RuntimeError("JSBSim load failed")
    f.set_dt(1 / 120)
    v0, h0, seconds = cfg["speed"], cfg["altitude"], cfg["seconds"]
    f["ic/h-agl-ft"] = h0 / 0.3048
    f["ic/u-fps"] = v0 / 0.3048
    f.run_ic()
    rows = []
    pilot = Pilot(case, cfg)
    for i in range(round(seconds * 120)):
        t = i / 120
        (aileron, elevator, rudder, throttle), state = pilot.sample(f, t)
        for key, value in zip(
            ["aileron", "elevator", "rudder", "throttle"],
            [aileron, elevator, rudder, throttle],
        ):
            f["fcs/" + key + "-cmd-norm"] = value
        row = dict(
            t=t,
            **state,
            aileron=aileron,
            elevator=elevator,
            rudder=rudder,
            throttle=throttle,
            rpm=f["propulsion/engine/propeller-rpm"],
            vertical_speed=f["velocities/h-dot-fps"] * 0.3048,
        )
        if not all(map(math.isfinite, row.values())):
            raise RuntimeError(f"{case} diverged at {t}")
        rows.append(row)
        if debug and i % 60 == 0:
            print(
                *(
                    round(x, 2)
                    for x in list(row.values())[:10]
                    + [row["wow"], row["east"], elevator]
                )
            )
        if not f.run():
            raise RuntimeError("flight stopped")
    return rows


def assess(rows, case, cfg):
    last = rows[-1]

    def series(k):
        return np.array([r[k] for r in rows])

    h = series("h")
    contact = series("wow") > 0
    result = {
        "final_altitude_m": last["h"],
        "final_speed_mps": last["v"],
        "peak_altitude_m": float(max(h)),
    }
    if case == "takeoff":
        idx = np.flatnonzero(contact)
        ok = (
            len(idx) > 0
            and not any(contact[-120:])
            and last["h"] > 3
            and last["vertical_speed"] > 0
            and max(abs(series("bank"))) < 20
        )
        if len(idx):
            result["liftoff_mps"] = rows[
                idx[-1] + 1 if idx[-1] + 1 < len(rows) else -1
            ]["v"]
    elif case == "landing":
        idx = np.flatnonzero(contact)
        ok = (
            len(idx) > 0
            and not contact[0]
            and all(contact[-120:])
            and last["v"] < 0.5
            and max(abs(series("bank"))) < 15
        )
        if len(idx):
            td = rows[idx[0]]
            result.update(
                touchdown_mps=td["v"],
                sink_mps=-td["vertical_speed"],
                touchdown_s=td["t"],
            )
            ok = ok and abs(td["vertical_speed"]) < 1.5
    elif case == "cruise":
        fixed = series("t") >= cfg.get("hold_after", 0)
        result.update(
            altitude_error_m=float(max(abs(h - cfg["altitude"]))),
            mean_speed_mps=float(series("v")[fixed].mean()),
        )
        ok = (
            result["altitude_error_m"] < 1
            and max(abs(series("v")[fixed] - cfg["speed"])) < 1
            and not any(contact)
        )
    else:
        result.update(
            rotation_deg=last["phase"],
            exit_heading_deg=last["heading"],
            exit_bank_deg=last["bank"],
            lateral_extent_m=float(np.ptp(series("east"))),
        )
        ok = (
            min(h) > 1
            and abs(last["phase"] - 360) < 10
            and abs(last["bank"]) < 6
            and abs(last["heading"]) < 6
            and abs(last["gamma"]) < 5
            and abs(last["h"] - cfg["altitude"]) < 4
            and max(h) > cfg["altitude"] + 5
            and max(abs(series("bank"))) > 165
        )
        if case == "loop":
            ok = ok and max(series("pitch")) > 75 and min(series("pitch")) < -75
        else:
            ok = (
                ok and result["lateral_extent_m"] > 3 and max(abs(series("pitch"))) < 70
            )
    return dict(passed=bool(ok), **result)


def suite(path, conditions, cases):
    out = path / "flights"
    out.mkdir(exist_ok=True)
    results = {}
    for case in cases:
        cfg = conditions[case]
        rows = run(path, case, cfg)
        with (out / (case + ".csv")).open("w", newline="") as file:
            writer = csv.DictWriter(file, fieldnames=rows[0])
            writer.writeheader()
            writer.writerows(rows)
        results[case] = assess(rows, case, cfg)
    (out / "results.json").write_text(json.dumps(results, indent=2))
    return results
