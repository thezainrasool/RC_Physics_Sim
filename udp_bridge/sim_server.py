"""Loopback-only JSBSim host. Wall time schedules steps but never changes their size."""

import argparse
import json
import math
import re
import socket
import sys
import time
from pathlib import Path
from xml.etree import ElementTree as ET

import jsbsim
import yaml

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "builder"))
# Explicit, so imports work even when PYTHONSAFEPATH stops Python adding them.
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(ROOT))
from flight import Pilot
if __package__:
    from .conditions import FIELD, settings, wind_at, drag_factor, impact
    from .stats import FlightStats
    from .battery import Battery
else:
    from conditions import FIELD, settings, wind_at, drag_factor, impact
    from stats import FlightStats
    from battery import Battery

MODELS = ROOT / "godot/jsbsim_root/aircraft"
CASES = yaml.safe_load((ROOT / "planes/conditions.yaml").read_text(encoding="utf8"))
DT = 1 / 120
FT = 0.3048
CHANNELS = ("aileron", "elevator", "rudder", "throttle")


def available():
    return sorted(
        d.name
        for d in MODELS.iterdir()
        if re.fullmatch("[a-zA-Z0-9_-]+", d.name)
        and all(
            (d / k).is_file() for k in (d.name + ".xml", d.name + ".glb", "hinges.json")
        )
    )


class Simulation:
    def __init__(self, name, case="manual", weather=None, endurance=0.0):
        self.weather = c = settings({} if weather is None else weather)
        self.collision = ""
        self.stats = FlightStats()
        self.ge = 1.0
        self.wind = wind_at(c, 0)
        if name not in available():
            raise ValueError(f"Unknown aircraft {name}")
        self.name = name
        self.case = case
        xml = ET.parse(MODELS / name / (name + ".xml"))

        def xyz(loc):
            return [float(loc.findtext(k)) for k in "xyz"]

        self.cg = xyz(xml.find('mass_balance/location[@name="CG"]'))
        self.span = float(xml.findtext("metrics/wingspan"))
        self.area = float(xml.findtext("metrics/wingarea"))
        wheels = [
            xyz(loc)
            for loc in xml.findall('ground_reactions/contact[@type="BOGEY"]/location')
        ]
        # Wheel coordinates denote contact patches in structural metres.
        clearance = self.cg[2] - min(w[2] for w in wheels) + 0.002 if wheels else 15
        self.cfg = (
            dict(CASES[case])
            if case != "manual"
            else {"speed": 0 if wheels else 14, "altitude": clearance}
        )
        # Keep the small initial tyre compression in the reference test.
        if case == "takeoff" and wheels and self.cfg["altitude"] < clearance - 0.007:
            self.cfg["altitude"] = clearance
        self.pilot = Pilot(case, self.cfg) if case != "manual" else None
        self.step = 0
        self.controls = (0.0, 0.0, 0.0, 0.0)
        self.done = False
        self.f = f = jsbsim.FGFDMExec(None)
        f.set_debug_level(0)
        f.set_aircraft_path(str(MODELS))
        if not f.load_model(name):
            raise RuntimeError(f"Failed to load {name}")
        f.set_dt(DT)
        if c["elevation"]:
            f["ic/terrain-elevation-ft"] = c["elevation"]/FT
        f["atmosphere/delta-T"] = (c["temperature"]-15+.0065*c["elevation"])*1.8
        f["ic/h-agl-ft"] = self.cfg["altitude"] / FT
        f["ic/u-fps"] = self.cfg["speed"] / FT
        if not f.run_ic():
            raise RuntimeError("Initial conditions failed")
        self.lat = f["position/lat-geod-deg"]
        self.lon = f["position/long-gc-deg"]
        self.phase = 0.0
        self.stall = 14.0
        self.stall_mps = 0.0
        perf = {}
        report = MODELS / name / "performance.json"
        if report.exists():
            perf = json.loads(report.read_text())
            self.stall = perf["alpha_peak_deg"]
            self.stall_mps = float(perf.get("stall_mps", 0.0))
        motor = xml.find("propulsion/engine")
        motor_w = 200.0
        if motor is not None:
            efile = MODELS / name / "Engines" / (motor.get("file", "") + ".xml")
            if efile.exists():
                watts = ET.parse(efile).findtext("power")
                motor_w = float(watts) if watts else motor_w
        self.battery = Battery(endurance, self.f["inertia/weight-lbs"] * 4.4482216, perf, motor_w)

    def position(self):
        f = self.f
        dlat = math.radians(f["position/lat-geod-deg"] - self.lat)
        dlon = math.remainder(math.radians(f["position/long-gc-deg"]-self.lon), math.tau)
        return [6378137 * dlon, f["position/h-agl-ft"]*FT, -6335439.327 * dlat]

    def advance(self, commands):
        if self.done:
            return
        f = self.f
        self.wind = wind_at(self.weather, self.step * DT)
        for axis, speed in zip(("north","east","down"),self.wind):
            f["atmosphere/wind-"+axis+"-fps"] = speed/FT
        if self.weather["ground_effect"]:
            self.ge = drag_factor(f["position/h-agl-ft"]*FT,self.span,self.area,
                                  f["aero/model/CL"], f["aero/model/CD"],
                                  f["aero/qbar-psf"]*self.area/FT**2)
            f["rc/ge-factor"] = self.ge
        self.controls = (
            self.pilot.sample(f, self.step / 120)[0] if self.pilot else commands
        )
        if self.battery.empty:
            self.controls = (*self.controls[:3], 0.0)
        for k, value in zip(CHANNELS, self.controls):
            f["fcs/" + k + "-cmd-norm"] = value
        sink_before = f["velocities/v-down-fps"] * FT
        airborne = not f["gear/wow"]
        if not f.run():
            raise RuntimeError("JSBSim stopped")
        self.step += 1
        self.battery.update(DT, f["propulsion/engine[0]/power-hp"] * 745.7)
        self.phase = (
            self.phase + f["propulsion/engine[0]/propeller-rpm"] * math.tau * DT / 60
        ) % math.tau
        x,h,z = self.position()
        self.collision = impact(x,h,z,f["attitude/phi-rad"],f["attitude/theta-rad"],
                                f["attitude/psi-rad"],self.span,FIELD["objects"])
        if airborne and f["gear/wow"] and sink_before>3.5:
            self.collision="Hard landing"
        if h<-.015:
            self.collision="Ground impact"
        self.stats.update(DT, x, h, z, f["velocities/vtrue-fps"]*FT, bool(f["gear/wow"]),
                          airborne, sink_before, self.collision)
        if self.collision: self.done = True
        if self.pilot and self.step >= round(120 * self.cfg["seconds"]):
            self.done = True

    def aero(self, prop):
        """Whole-aircraft coefficient from the model's force (lbf) / (qbar S)."""
        try:
            q = self.f["aero/qbar-psf"] * self.f["metrics/Sw-sqft"]
            return self.f[prop] / q if q > 0.05 else 0.0
        except Exception:  # reference models without the rc tables
            return 0.0

    def state(self):
        f = self.f
        # WGS84 local tangent approximation at the equatorial field origin.
        h = f["position/h-agl-ft"] * FT
        s = {
            "t": self.step / 120,
            "step": self.step,
            "model": self.name,
            "case": self.case,
            "done": self.done,
            "cg": self.cg,
            "span": self.span,
            "pos": self.position(),
            "wind": self.wind,
            "weather": self.weather,
            "collision": self.collision,
            "ge": self.ge,
            "temperature": f["atmosphere/T-R"] / 1.8-273.15,
            "density": f["atmosphere/rho-slugs_ft3"] * 515.37882,
            "ground_speed": f["velocities/vg-fps"]*FT,
            "lat": f["position/lat-geod-deg"],
            "lon": f["position/long-gc-deg"],
            "alt_m": h,
            "phi": f["attitude/phi-rad"],
            "theta": f["attitude/theta-rad"],
            "psi": f["attitude/psi-rad"],
            "vc_kts": f["velocities/vc-kts"],
            "speed": f["velocities/vtrue-fps"] * FT,
            "alpha": f["aero/alpha-deg"],
            "ail": f["fcs/left-aileron-pos-rad"],
            "right": f["fcs/right-aileron-pos-rad"],
            "ele": f["fcs/elevator-pos-rad"],
            "rud": f["fcs/rudder-pos-rad"],
            "rpm": f["propulsion/engine[0]/propeller-rpm"],
            "phase": self.phase,
            "commands": self.controls,
            "thr": self.controls[3],
            "wow": bool(f["gear/wow"]),
            "stall": self.stall,
            "stall_mps": self.stall_mps,
            "stats": self.stats.summary(),
            "battery": self.battery.summary(),
            "nz": f["accelerations/Nz"],
            "vs": f["velocities/h-dot-fps"] * FT,
            "power_w": self.battery.draw_w,
            "cl": self.aero("aero/model/CL"),
            "cd": self.aero("aero/model/CD"),
        }
        if not all(
            math.isfinite(x)
            for x in [
                *self.controls,
                *s["pos"],
                *(x for x in s.values() if isinstance(x, float)),
            ]
        ):
            raise RuntimeError("Nonfinite JSBSim state")
        return s


def parse(data):
    try:
        d = json.loads(data)
        if not isinstance(d, dict):
            return None
        if (
            type(d.get("epoch")) != int
            or type(d.get("seq")) != int
            or type(d.get("paused")) != bool
        ):
            return None
        if d["case"] not in ["manual", *CASES]:
            return None
        values = [float(d[k]) for k in ("ail", "ele", "rud", "thr")]
        if not all(math.isfinite(x) for x in values):
            return None
        d["weather"] = settings(d.get("weather", {}))
        d["endurance"] = min(10.0, max(0.0, float(d.get("endurance", 0.0))))
        d["axes"] = tuple(
            min(1.0, max(0.0 if i == 3 else -1.0, x)) for i, x in enumerate(values)
        )
        return d
    except (KeyError, ValueError, TypeError, OverflowError):
        return None


def serve(name, port=5006, joysticks=None, lockstep=False):
    if joysticks is None:
        if __package__:
            from .joysticks import Joysticks
        else:
            from joysticks import Joysticks
        joysticks = Joysticks()
    sim = Simulation(name)
    models = available()
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", port))
        sock.setblocking(lockstep)
        if lockstep:
            # Recording mode: one 120 Hz step per command, no wall clock, so a
            # client rendering slower than real time (Godot movie writer)
            # still sees exact simulation time. Never used for normal flight.
            sock.settimeout(30)
        print(f"READY {name} 120 Hz / 60 Hz", flush=True)
        tick = 0
        epoch = seq = -1
        receiver = ""
        last = -1e9
        paused = True
        error = ""
        deadline = time.monotonic()
        while lockstep:
            try:
                raw, peer = sock.recvfrom(4096)
            except socket.timeout:
                return
            if peer != ("127.0.0.1", port - 1):
                continue
            cmd = parse(raw)
            if cmd is None or cmd["seq"] <= seq:
                continue
            if cmd["epoch"] != epoch:
                if cmd.get("model", name) not in models:
                    models = available()  # the in-app builder may have added one
                if cmd.get("model", name) not in models:
                    continue
                epoch = cmd["epoch"]
                sim = Simulation(cmd.get("model", name), cmd["case"], cmd["weather"], cmd["endurance"])
                error = ""
            elif sim.pilot and cmd["case"] == "manual" and not sim.done:
                sim.pilot = None
                sim.case = "manual"
            seq = cmd["seq"]
            if not cmd["paused"] and not error:
                try:
                    sim.advance(cmd["axes"])
                except RuntimeError as exc:
                    error = str(exc)
            state = sim.state()
            state.update(devices={}, models=models, epoch=epoch, seq=seq,
                         paused=cmd["paused"], error=error, stale=False)
            sock.sendto(json.dumps(state, allow_nan=False, separators=(",", ":")).encode(),
                        ("127.0.0.1", port - 1))
        while True:
            now = time.monotonic()
            if now < deadline:
                time.sleep(deadline - now)
                continue
            # Limit catch-up after OS sleep, breakpoints or long startup.
            deadline = max(deadline + DT, now - 3 * DT)
            for _ in range(128):
                try:
                    raw, peer = sock.recvfrom(4096)
                except BlockingIOError:
                    break
                except ConnectionResetError:
                    break
                if peer != ("127.0.0.1", port - 1):
                    continue
                cmd = parse(raw)
                if cmd is None or cmd["seq"] <= seq:
                    continue
                if cmd["epoch"] != epoch:
                    model = cmd.get("model", name)
                    if model not in models:
                        models = available()  # the in-app builder may have added one
                    if model not in models:
                        continue
                    epoch = cmd["epoch"]
                    sim = Simulation(model, cmd["case"],cmd["weather"],cmd["endurance"])
                    error = ""
                elif sim.pilot and cmd["case"] == "manual" and not sim.done:
                    sim.pilot = None
                    sim.case = "manual"
                last = now
                seq = cmd["seq"]
                paused = cmd["paused"]
                controls = cmd["axes"]
                receiver = str(cmd.get("receiver", ""))
            devices = joysticks.sample()
            if receiver.startswith("usb") and receiver not in devices:
                paused = True
                controls = (0., 0., 0., 0.)
            stale = now - last > 0.45
            if not stale and not paused and not error:
                try:
                    sim.advance(controls)
                except RuntimeError as exc:
                    error = str(exc)
            if tick % 2 == 0 and epoch >= 0:
                try:
                    state = sim.state()
                except RuntimeError as exc:
                    error = str(exc)
                    sim = Simulation(sim.name, weather=sim.weather, endurance=sim.battery.endurance_h)
                    state = sim.state()
                state.update(
                    devices=devices,
                    models=models,
                    epoch=epoch,
                    seq=seq,
                    paused=paused or stale,
                    error=error,
                    stale=stale,
                )
                sock.sendto(
                    json.dumps(state, allow_nan=False, separators=(",", ":")).encode(),
                    ("127.0.0.1", port - 1),
                )
            tick += 1


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--aircraft", choices=available(), default="aeroscout_s2")
    cli.add_argument("--lockstep", action="store_true", help="recording mode, see serve()")
    args = cli.parse_args()
    serve(args.aircraft, lockstep=args.lockstep)
