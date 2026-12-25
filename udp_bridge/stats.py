"""Per-flight statistics in simulation time (v0.8b).

One FlightStats belongs to one Simulation, so it is naturally segmented by
aircraft and reset epoch. Everything uses the fixed 120 Hz step, never wall
time, so a paused or slow client cannot change the numbers.
"""

import math

# Paved runway in Godot field coordinates (x east, z = -north), metres.
RUNWAY_HALF_WIDTH = 4.5
RUNWAY_Z = (-230.0, 10.0)
HARD_LANDING_MPS = 3.5


def on_runway(x, z):
    return abs(x) <= RUNWAY_HALF_WIDTH and RUNWAY_Z[0] <= z <= RUNWAY_Z[1]


def outcome(collision):
    """Classify a collision string from the host into a short event kind."""
    if not collision:
        return ""
    if collision == "Hard landing":
        return "hard_landing"
    if collision == "Field boundary":
        return "left_field"
    if collision == "Ground impact":
        return "ground_impact"
    return "obstacle"


class FlightStats:
    def __init__(self):
        self.time = 0.0
        self.airborne_time = 0.0
        self.distance = 0.0
        self.peak_speed = 0.0
        self.peak_height = 0.0
        self.landings = 0
        self.runway_landings = 0
        self.last_touchdown = None  # dict(sink, speed, runway, x, z, t)
        self.event = ""
        self._last = None

    def update(self, dt, x, h, z, speed, wow, was_airborne, sink_before, collision):
        self.time += dt
        if not wow:
            self.airborne_time += dt
        if self._last is not None:
            self.distance += math.hypot(x - self._last[0], z - self._last[1])
        self._last = (x, z)
        self.peak_speed = max(self.peak_speed, speed)
        self.peak_height = max(self.peak_height, h)
        if was_airborne and wow:
            runway = on_runway(x, z)
            self.last_touchdown = dict(
                sink=round(sink_before, 3),
                speed=round(speed, 3),
                runway=runway,
                x=round(x, 2),
                z=round(z, 2),
                t=round(self.time, 4),
            )
            if sink_before <= HARD_LANDING_MPS:
                self.landings += 1
                self.runway_landings += runway
        kind = outcome(collision)
        if kind and not self.event:
            self.event = kind

    def summary(self):
        return dict(
            time=round(self.time, 4),
            airborne=round(self.airborne_time, 4),
            distance=round(self.distance, 2),
            peak_speed=round(self.peak_speed, 3),
            peak_height=round(self.peak_height, 3),
            landings=self.landings,
            runway_landings=self.runway_landings,
            touchdown=self.last_touchdown,
            event=self.event,
        )
