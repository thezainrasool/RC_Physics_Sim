"""Flight battery sized from a chosen endurance (v1.2).

The pilot sets endurance in hours: how long the pack lasts in level cruise.
Capacity follows from the aircraft itself, so a heavier or draggier design
needs a bigger pack for the same endurance:

    shaft power at cruise   P = W * V_cruise / (L/D) / eta_prop
    electrical at cruise    P_e = P / eta_motor + avionics
    capacity                E = P_e * endurance

In flight the draw is the motor's shaft power from JSBSim divided by the
motor/ESC efficiency, plus avionics. At 0 % the ESC cuts the motor (soft
low-voltage cutoff) and the aircraft must glide. Endurance 0 means unlimited.
Everything is in simulation time, so pausing never drains the pack.
"""

import math

ETA_PROP = 0.65
ETA_MOTOR = 0.80
AVIONICS_W = 1.5
CELL_V = 3.7
LOW = 0.20


def cells_for(motor_w):
    """A plausible LiPo cell count for the motor size (display only)."""
    if motor_w <= 120:
        return 2
    if motor_w <= 450:
        return 3
    if motor_w <= 1200:
        return 4
    return 6


class Battery:
    def __init__(self, endurance_h, weight_n, perf, motor_w):
        self.endurance_h = max(0.0, float(endurance_h or 0.0))
        self.unlimited = self.endurance_h <= 0.0
        v = float(perf.get("cruise_mps") or 12.0)
        ld = max(2.0, float(perf.get("best_ld") or 8.0))
        self.cruise_w = weight_n * v / ld / ETA_PROP / ETA_MOTOR + AVIONICS_W
        self.capacity_wh = self.cruise_w * self.endurance_h
        self.cells = cells_for(motor_w)
        self.used_wh = 0.0
        self.draw_w = AVIONICS_W
        self.smooth_w = self.cruise_w
        self.peak_w = 0.0

    @property
    def soc(self):
        if self.unlimited or self.capacity_wh <= 0:
            return 1.0
        return max(0.0, 1.0 - self.used_wh / self.capacity_wh)

    @property
    def empty(self):
        return not self.unlimited and self.soc <= 0.0

    def limit(self, throttle):
        """Throttle actually reaching the motor (cut when empty)."""
        return 0.0 if self.empty else throttle

    def update(self, dt, shaft_w):
        self.draw_w = max(0.0, shaft_w) / ETA_MOTOR + AVIONICS_W
        self.peak_w = max(self.peak_w, self.draw_w)
        k = 1.0 - math.exp(-dt / 3.0)
        self.smooth_w += (self.draw_w - self.smooth_w) * k
        if not self.unlimited:
            self.used_wh = min(self.capacity_wh, self.used_wh + self.draw_w * dt / 3600.0)

    def summary(self):
        left_wh = (1.0 - self.used_wh / self.capacity_wh) * self.capacity_wh if self.capacity_wh > 0 else 0.0
        volts = self.cells * CELL_V
        return dict(
            unlimited=self.unlimited,
            soc=round(self.soc, 5),
            low=(not self.unlimited) and self.soc <= LOW,
            empty=self.empty,
            endurance_h=self.endurance_h,
            capacity_wh=round(self.capacity_wh, 3),
            used_wh=round(self.used_wh, 4),
            draw_w=round(self.draw_w, 2),
            cruise_w=round(self.cruise_w, 2),
            peak_w=round(self.peak_w, 2),
            minutes_left=None if self.unlimited else round(left_wh / max(self.smooth_w, 0.5) * 60.0, 2),
            cells=self.cells,
            mah=round(self.capacity_wh / volts * 1000.0) if volts else 0,
        )
