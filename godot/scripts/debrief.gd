extends "res://scripts/hangar.gd"
# v1.2 post-flight aerodynamic performance report. Opens by itself when a
# flight ends (demo complete, crash, or landed and stopped), and from the
# hangar. Numbers come from the 10 Hz flight recording and the host's stats.
signal fly_again
signal to_hangar

const LINE := Color("8cc4ff")
const REF := Color("ffd08b")

class Chart extends Control:
    var xs := PackedFloat32Array()
    var ys := PackedFloat32Array()
    var ref := NAN
    var lo := 0.0
    var hi := 1.0
    var color := Color("8cc4ff")
    func setup(t: PackedFloat32Array, y: PackedFloat32Array, reference: float, floor_value: float, tint: Color):
        xs = t
        ys = y
        ref = reference
        color = tint
        lo = floor_value
        for v in ys: lo = minf(lo, v)
        hi = floor_value + 1.0
        for v in ys: hi = maxf(hi, v)
        if not is_nan(ref): hi = maxf(hi, ref)
        hi += (hi - lo) * 0.08
        queue_redraw()
    func _draw():
        var w := size.x
        var h := size.y
        for i in range(4):
            var gy := h * i / 3.0
            draw_line(Vector2(0, gy), Vector2(w, gy), Color(1, 1, 1, 0.06), 1.0)
        if xs.size() < 2: return
        var t0 := xs[0]
        var t1 := maxf(xs[xs.size()-1], t0 + 0.1)
        var pts := PackedVector2Array()
        # At most ~2 points per pixel; the recording is 10 Hz.
        var stride := maxi(1, xs.size() / int(w * 2))
        for i in range(0, xs.size(), stride):
            pts.append(Vector2((xs[i]-t0)/(t1-t0)*w, h - (ys[i]-lo)/(hi-lo)*h))
        if not is_nan(ref):
            var ry := h - (ref-lo)/(hi-lo)*h
            var x := 0.0
            while x < w:
                draw_line(Vector2(x, ry), Vector2(minf(x+6, w), ry), REF, 1.5)
                x += 11
        var fill := pts.duplicate()
        fill.append(Vector2(pts[pts.size()-1].x, h))
        fill.append(Vector2(pts[0].x, h))
        if not Geometry2D.triangulate_polygon(fill).is_empty():
            draw_colored_polygon(fill, Color(color, 0.12))
        draw_polyline(pts, color, 2.0, true)

var report := {}

func open_debrief(log, perf: Dictionary, title_line: String):
    report = log.summary()
    report["ld_estimate"] = perf.get("best_ld", 0.0)
    report.notes = log.coach(report)
    visible = true
    layer = 11
    build_debrief(log, title_line)
    enter(body, 12.0, 0.0, 0.26)

func tile(x, y, w, label, value, unit, tint := FG):
    card(x, y, w, 86, "112639")
    label_at(x+16, y+12, w-24, label, 14, SOFT)
    var v: Label = label_at(x+16, y+34, w-24, value, 28, tint)
    v.add_theme_font_override("font", font("number"))
    v.size.y = 40
    if unit != "":
        var u: Label = label_at(x+16, y+34, w-24, unit, 13, SOFT)
        u.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        u.position.y += 14

func chart(x, y, w, h, label, now_text, t, values, ref, floor_value, tint := LINE, ref_text := ""):
    card(x, y, w, h, "112639")
    label_at(x+16, y+12, w-140, label, 14, SOFT)
    var r: Label = label_at(x+w-136, y+10, 120, now_text, 14, FG)
    r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    if ref_text != "":
        label_at(x+16, y+h-26, w-32, ref_text, 12, REF)
    var c := Chart.new()
    c.mouse_filter = Control.MOUSE_FILTER_IGNORE
    put(c, x+16, y+40, w-32, h-(74 if ref_text != "" else 56))
    c.setup(t, values, ref, floor_value, tint)

func row(x, y, w, name, value, tint := FG):
    label_at(x, y, w*0.6, name, 14, SOFT)
    var v: Label = label_at(x + w*0.55, y, w*0.45, value, 14, tint)
    v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

static func clock(seconds: float) -> String:
    var s := int(round(seconds))
    return "%d:%02d" % [s / 60, s % 60]

func build_debrief(log, title_line: String):
    if body:
        body.hide()
        body.queue_free()
    body = Control.new()
    body.size = Vector2(1280,720)
    add_child(body)
    var o := report
    block(0,0,1280,720,"0a1622f6")
    label_at(66,24,700,"Flight report",31)
    label_at(67,70,900,title_line,14,SOFT)
    button(904,36,158,"Hangar",func(): to_hangar.emit())
    button(1074,36,158,"Fly again",func(): fly_again.emit(),true)
    # Headline numbers.
    var bat_text := "—" if o.unlimited else "%.1f" % o.energy_wh
    var tiles := [
        ["Flight time", clock(o.duration), "min:s", FG],
        ["Distance", "%.0f" % o.distance, "m", FG],
        ["Top speed", "%.1f" % o.v_max, "m/s", FG],
        ["Peak load", "%.1f" % o.nz_max, "g", AMBER if o.nz_max > 3.0 else FG],
        ["Best L/D", "%.1f" % o.ld_best if o.ld_best > 0 else "—", "steady", TEAL],
        ["Energy used", bat_text, "Wh", FG],
    ]
    for i in range(6):
        var t = tiles[i]
        tile(46 + i*200, 104, 186, t[0], t[1], t[2], t[3])
    # Traces.
    var ts: PackedFloat32Array = log.times()
    var n: int = ts.size()
    var last := func(col: int) -> float: return log.rows[n-1][col] if n else 0.0
    chart(46, 204, 365, 172, "Height, m above ground", "peak %.1f" % o.peak_height, ts, log.column(1), NAN, 0.0)
    chart(425, 204, 365, 172, "Airspeed, m/s", "now %.1f" % last.call(2), ts, log.column(2), o.stall_v if o.stall_v > 0 else NAN, 0.0, LINE,
        "- - stall speed %.1f m/s" % o.stall_v if o.stall_v > 0 else "")
    chart(46, 390, 365, 172, "Angle of attack, deg", "max %.1f" % o.alpha_max, ts, log.column(3), o.stall_a, -5.0, Color("8fb8ff"),
        "- - stall angle %.1f°" % o.stall_a)
    if o.unlimited:
        chart(425, 390, 365, 172, "Electrical power, W", "peak %.0f" % o.power_peak, ts, log.column(8), NAN, 0.0, Color("c9a7ff"))
    else:
        var soc: PackedFloat32Array = log.column(9)
        for i in range(soc.size()): soc[i] *= 100.0
        chart(425, 390, 365, 172, "Battery, %", "%.0f %% left" % (o.soc_end*100.0), ts, soc, 20.0, 0.0,
            GREEN if o.soc_end > 0.2 else RED, "- - 20 % reserve")
    # Aerodynamics, battery and landing details.
    card(804, 204, 428, 490, "112639")
    var y := 218
    label_at(824, y, 380, "Aerodynamics", 16, FG)
    y += 26
    var margin_txt := "—"
    if o.stall_v > 0 and o.v_min_air > 0:
        margin_txt = "%.1f m/s   (%.2f× stall)" % [o.v_min_air, o.v_min_air / o.stall_v]
    row(824, y, 388, "Slowest airborne", margin_txt, AMBER if o.stall_v > 0 and o.v_min_air > 0 and o.v_min_air < 1.2*o.stall_v else FG); y += 24
    row(824, y, 388, "Highest angle of attack", "%.1f°  of  %.1f°" % [o.alpha_max, o.stall_a], AMBER if o.stall_events > 0 else FG); y += 24
    row(824, y, 388, "Near stall", "%.1f s   (%d×)" % [o.near_stall_s, o.stall_events]); y += 24
    row(824, y, 388, "Load factor range", "%.1f  to  %.1f g" % [o.nz_min, o.nz_max]); y += 24
    row(824, y, 388, "Best climb  /  sink", "%.1f  /  %.1f m/s" % [o.climb_max, o.sink_max]); y += 24
    row(824, y, 388, "L/D  best  /  mean steady", ("%.1f  /  %.1f" % [o.ld_best, o.ld_avg]) if o.ld_best > 0 else "—"); y += 24
    row(824, y, 388, "Highest CL", "%.2f" % o.cl_max); y += 34
    label_at(824, y, 380, "Battery", 16, FG)
    y += 26
    if o.unlimited:
        row(824, y, 388, "Pack", "Unlimited"); y += 24
        row(824, y, 388, "Mean  /  peak power", "%.0f  /  %.0f W" % [o.power_avg, o.power_peak]); y += 24
    else:
        row(824, y, 388, "Used  of  pack", "%.1f  of  %.1f Wh" % [o.energy_wh, o.capacity_wh]); y += 24
        row(824, y, 388, "Mean  /  peak power", "%.0f  /  %.0f W" % [o.power_avg, o.power_peak]); y += 24
        row(824, y, 388, "Endurance at this mean power", "%.0f min" % o.endurance_proj_min if o.endurance_proj_min > 0 else "—"); y += 24
    y += 10
    label_at(824, y, 380, "Landing", 16, FG)
    y += 26
    var td = o.touchdown
    if td is Dictionary:
        row(824, y, 388, "Touchdown sink  /  speed", "%.2f m/s  /  %.1f m/s" % [td.sink, td.speed], RED if o.grade == "Hard" else FG); y += 24
        row(824, y, 388, "Surface and grade", ("runway" if td.runway else "grass") + ", " + o.grade, GREEN if o.grade == "Smooth" else (AMBER if o.grade == "Firm" else RED))
    else:
        row(824, y, 388, "Touchdown", "none" if o.grade == "" else o.grade, RED if o.grade != "" else FG)
    # Coach notes.
    card(46, 576, 744, 118, "112639")
    label_at(66, 590, 300, "Notes", 16, FG)
    for i in range(mini(3, o.notes.size())):
        var note: Label = label_at(66, 616 + i*24, 704, "–  " + o.notes[i], 15, FG)
        note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        note.tooltip_text = o.notes[i]
    label_at(824, 664, 388, "Simulation results, not measurements.", 13, Color("80868f"))

func _unhandled_key_input(event):
    if visible and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
        fly_again.emit()
