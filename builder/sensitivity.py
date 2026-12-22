import csv

import aero
import mass_props
import schema
import vlm

p = schema.load("planes/aeroscout_s2.yaml")
plane = aero.airplane(p, mass_props.compute(p))
with open("validation/sensitivity.csv", "w", newline="") as f:
    for i, (s, c, r) in enumerate(
        [
            (30, 12, 0.01),
            (30, 12, 0.02),
            (30, 12, 0.04),
            (40, 16, 0.01),
            (40, 16, 0.04),
            (45, 18, 0.02),
        ]
    ):
        row = dict(wake_mac=r, **vlm.solve(plane, 14, s, c, wake=r))
        if i == 0:
            w = csv.DictWriter(f, fieldnames=row)
            w.writeheader()
        w.writerow(row)
        f.flush()
