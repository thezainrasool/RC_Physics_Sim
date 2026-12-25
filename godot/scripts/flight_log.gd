extends RefCounted
# v1.2 flight recorder for the post-flight aerodynamic report. Samples the
# newest host state at 10 Hz of simulation time (so pauses and frame rate do
# not change it), one recording per flight epoch.
const RATE := 0.1
var epoch := -1
var last_t := -1.0
var rows := []          # [t, h, v, alpha, nz, cl, cd, vs, power, soc, thr, wow]
var final := {}         # newest state of this flight

func clear(new_epoch := -1):
    epoch = new_epoch
    last_t = -1.0
    rows.clear()
    final = {}

func record(s: Dictionary):
    if s.is_empty() or s.get("error",""):
        return
    if s.get("epoch",-1) != epoch:
        clear(s.get("epoch",-1))
    final = s
    var t: float = s.get("t",0.0)
    if t < last_t + RATE - 1e-6:
        return
    last_t = t
    var b: Dictionary = s.get("battery",{})
    rows.append([t, s.get("alt_m",0.0), s.get("speed",0.0), (s.get("alpha",0.0) if s.get("speed",0.0) > 3.0 else 0.0), s.get("nz",1.0),
        s.get("cl",0.0), s.get("cd",0.0), s.get("vs",0.0), s.get("power_w",0.0),
        b.get("soc",1.0), s.get("thr",0.0), s.get("wow",true)])

func column(i: int) -> PackedFloat32Array:
    var out := PackedFloat32Array()
    for r in rows: out.append(float(r[i]))
    return out

func times() -> PackedFloat32Array:
    return column(0)

# Everything the report shows, from the recording and the host's own stats.
func summary() -> Dictionary:
    var s := final
    var stats: Dictionary = s.get("stats",{})
    var bat: Dictionary = s.get("battery",{})
    var stall_v: float = s.get("stall_mps",0.0)
    var stall_a: float = s.get("stall",14.0)
    var air := rows.filter(func(r): return not r[11] and r[2] > 1.0)
    var out := {
        "duration": stats.get("time",0.0), "airborne": stats.get("airborne",0.0),
        "distance": stats.get("distance",0.0), "peak_height": stats.get("peak_height",0.0),
        "v_max": 0.0, "v_min_air": 0.0, "v_avg_air": 0.0, "stall_v": stall_v, "stall_a": stall_a,
        "alpha_max": 0.0, "near_stall_s": 0.0, "stall_events": 0, "nz_max": 1.0, "nz_min": 1.0,
        "climb_max": 0.0, "sink_max": 0.0, "ld_best": 0.0, "ld_avg": 0.0, "cl_max": 0.0,
        "energy_wh": bat.get("used_wh",0.0), "power_avg": 0.0, "power_peak": bat.get("peak_w",0.0),
        "capacity_wh": bat.get("capacity_wh",0.0), "unlimited": bat.get("unlimited",true),
        "soc_end": bat.get("soc",1.0), "endurance_proj_min": 0.0, "battery_empty": bat.get("empty",false),
        "touchdown": stats.get("touchdown"), "landings": stats.get("landings",0),
        "event": stats.get("event",""), "grade": "", "notes": [],
    }
    for r in rows: out.v_max = maxf(out.v_max, r[2])
    if not air.is_empty():
        var vmin := 1e9
        var vsum := 0.0
        var ld_sum := 0.0
        var ld_n := 0
        var above := false
        for r in air:
            vmin = minf(vmin, r[2])
            vsum += r[2]
            out.alpha_max = maxf(out.alpha_max, r[3])
            out.nz_max = maxf(out.nz_max, r[4])
            out.nz_min = minf(out.nz_min, r[4])
            out.climb_max = maxf(out.climb_max, r[7])
            out.sink_max = maxf(out.sink_max, -r[7])
            out.cl_max = maxf(out.cl_max, r[5])
            var near: bool = r[3] >= stall_a - 1.0
            if near: out.near_stall_s += RATE
            if near and not above: out.stall_events += 1
            above = near
            # Efficiency only in near-steady flight: load factor about 1, lifting.
            if absf(r[4] - 1.0) < 0.12 and r[5] > 0.1 and r[6] > 1e-4:
                var ld: float = r[5] / r[6]
                out.ld_best = maxf(out.ld_best, ld)
                ld_sum += ld
                ld_n += 1
        out.v_min_air = vmin
        out.v_avg_air = vsum / air.size()
        if ld_n: out.ld_avg = ld_sum / ld_n
    var flown: float = maxf(out.duration, 1e-3)
    out.power_avg = out.energy_wh * 3600.0 / flown if out.energy_wh > 0 else 0.0
    if not out.unlimited and out.power_avg > 0:
        out.endurance_proj_min = out.capacity_wh / out.power_avg * 60.0
    var td = out.touchdown
    if out.event in ["ground_impact","obstacle","left_field"]: out.grade = "Crash"
    elif out.event == "hard_landing": out.grade = "Hard landing"
    elif td is Dictionary:
        out.grade = "Smooth" if td.sink < 0.6 else ("Firm" if td.sink < 1.5 else "Hard")
    out.notes = coach(out)
    return out

# Plain-language observations, worst first. Each is backed by a number above.
func coach(o: Dictionary) -> Array:
    var n := []
    if o.grade == "Crash": n.append("The flight ended in a crash. Check the airspeed and angle-of-attack traces just before the end.")
    if o.battery_empty: n.append("The battery ran flat and the motor cut. Plan the landing with 20 % reserve.")
    if o.stall_events > 0:
        n.append("Angle of attack came within 1° of stall %d time%s (%.1f s in total)." % [o.stall_events, "" if o.stall_events==1 else "s", o.near_stall_s])
    if o.stall_v > 0 and o.v_min_air > 0 and o.v_min_air < 1.2 * o.stall_v:
        n.append("Slowest airborne speed %.1f m/s is %.0f %% of stall speed. Keep 1.3× stall (%.1f m/s) on approach." % [o.v_min_air, 100.0*o.v_min_air/o.stall_v, 1.3*o.stall_v])
    if o.nz_max > 3.0: n.append("Peak load factor %.1f g. Light RC structures are often designed around 4–6 g." % o.nz_max)
    var td = o.touchdown
    if td is Dictionary and o.grade in ["Firm","Hard"]:
        n.append("Touchdown sink rate %.2f m/s. Flare a little earlier to bring it under 0.6 m/s." % td.sink)
    if td is Dictionary and o.grade == "Smooth": n.append("Smooth touchdown at %.2f m/s sink." % td.sink)
    if td is Dictionary and not td.get("runway",true): n.append("Touched down on the grass, off the paved runway.")
    if o.ld_best > 0: n.append("Best steady L/D %.1f; the builder estimated %.1f." % [o.ld_best, o.get("ld_estimate",0.0)] if o.get("ld_estimate",0.0) > 0 else "Best steady L/D %.1f." % o.ld_best)
    if n.is_empty(): n.append("Clean flight: no stall approaches, no hard touchdown.")
    return n.slice(0, 5)
