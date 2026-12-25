extends CanvasLayer
# v1.3 flight HUD: round instruments in the corners, a compass top-left and a
# toolbar along the top that shows when the mouse goes near it. Everything
# else is off the screen unless it matters right now (alerts, help on start).

const UI = preload("res://scripts/setup.gd")
const FACE := Color(0.05, 0.10, 0.17, 0.62)
const RIM := Color(1, 1, 1, 0.85)
const TICK := Color(1, 1, 1, 0.92)
const GREEN := Color("39d353")
const YELLOW := Color("f5d142")
const RED := Color("ff4d4d")
const BLUE := Color("2f6db5")
const SHADOW := Color(0, 0, 0, 0.45)

var drag := preload("res://scripts/mouse_stick.gd").new()
var gauges: Gauges
var bar: Toolbar
var alert: Label
var help: Label
var nameplate: Label
var status: Label
var source: Label
var conditions_label: Label
var help_until := 0.0
var last_case := ""

static func caption(parent: Node, x: float, y: float, w: float, txt: String, size: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    var l := Label.new()
    l.position = Vector2(x, y)
    l.size = Vector2(w, size + 8)
    l.text = txt
    l.horizontal_alignment = align
    l.add_theme_font_override("font", UI.font("hud_caps"))
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    l.add_theme_constant_override("outline_size", 4)
    l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
    l.mouse_filter = Control.MOUSE_FILTER_IGNORE
    parent.add_child(l)
    return l

func _ready():
    gauges = Gauges.new()
    gauges.size = Vector2(1280, 720)
    gauges.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(gauges)
    bar = Toolbar.new()
    bar.size = Vector2(1280, 150)
    bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(bar)
    nameplate = caption(self, 896, 18, 362, "RC FLIGHT", 15, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
    status = caption(self, 896, 40, 362, "CONNECTING", 11, Color(1, 1, 1, 0.72), HORIZONTAL_ALIGNMENT_RIGHT)
    source = caption(self, 896, 58, 362, "KEYBOARD", 11, Color(1, 1, 1, 0.72), HORIZONTAL_ALIGNMENT_RIGHT)
    conditions_label = caption(self, 20, 214, 300, "", 11, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER)
    conditions_label.size.x = 176
    alert = caption(self, 0, 150, 1280, "", 18, Color("ffd36b"), HORIZONTAL_ALIGNMENT_CENTER)
    alert.add_theme_font_override("font", UI.font("hud_heading"))
    alert.add_theme_constant_override("outline_size", 7)
    help = caption(self, 395, 690, 490, "", 11, Color(1, 1, 1, 0.78), HORIZONTAL_ALIGNMENT_CENTER)
    help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    help.size = Vector2(490, 30)
    help.position.y = 676
    add_child(drag)
    drag.visible = false

# Toolbar hit for the flight scene's _input: returns the key to run, or -1.
func toolbar_key(event: InputEvent) -> int:
    if not visible: return -1
    return bar.key_at(event)

func refresh(s: Dictionary, chase: bool, lost: bool):
    if lost and not s.is_empty():
        alert.text = "FLIGHT LINK LOST  /  paused until the host answers"
        return
    if lost or s.is_empty():
        alert.text = "Waiting for JSBSim on localhost"
        return
    var now := Time.get_ticks_msec() / 1000.0
    if s.case != last_case or s.t < 0.2:
        if s.case != last_case or help_until < now: help_until = now + 10.0
        last_case = s.case
    gauges.state = s
    gauges.queue_redraw()
    bar.chase = chase
    bar.paused = bool(s.get("paused", false))
    nameplate.text = preload("res://scripts/hangar.gd").pretty(s.model).to_upper()
    var mode = "ON GROUND" if s.wow else ("SETTLING" if s.t < 0.25 and s.speed < 0.5 else "AIRBORNE")
    status.text = s.case.replace("_", " ").to_upper() + "   •   " + mode
    alert.text = ""
    var b: Dictionary = s.get("battery", {})
    if s.error: alert.text = "FLIGHT MODEL STOPPED  /  R to reset"
    elif s.done: alert.text = "DEMO COMPLETE  /  R repeat   •   M manual"
    elif s.paused: alert.text = "PAUSED  /  P to resume"
    elif s.speed >= 0.5 and s.alpha >= s.stall and not s.wow: alert.text = "STALL"
    elif not s.wow and s.get("stall_mps", 0.0) > 0 and s.speed < 1.2 * s.stall_mps and s.alt_m > 1.0: alert.text = "LOW AIRSPEED  /  lower the nose, add power"
    elif b.get("empty", false): alert.text = "BATTERY EMPTY  /  motor cut, glide to a landing"
    elif b.get("low", false) and not s.wow: alert.text = "LOW BATTERY  /  land now"
    if s.case != "manual" and not s.done:
        help.text = "1–5 DEMOS   •   SPACE TAKE CONTROL   •   C B O V VIEWS   •   P PAUSE   •   R RESTART   •   M MANUAL   •   ESC HANGAR"
    else:
        help.text = "W/S POWER   •   A/D ROLL   •   ↑/↓ PITCH   •   Q/E YAW   •   X CUT   •   C B O V VIEWS   •   T SMOKE   •   P PAUSE   •   ESC HANGAR"
    help.visible = now < help_until or s.paused or s.done

# Kept for the flight report wiring; the battery is drawn by the gauges.
func show_battery(_b: Dictionary):
    pass

func show_input(radio, held, notice, mode, paused):
    var name_short = {"keys":"KEYBOARD","mouse":"MOUSE"}.get(radio.active, "GAMEPAD" if radio.active.begins_with("pad") else "USB RADIO")
    var high = radio.high or held.get(KEY_SHIFT, false)
    source.text = "%s   •   %s RATES" % [name_short, "HIGH" if high else "LOW"]
    if radio.active == "mouse" and mode == "manual":
        help.text = "DRAG STEER   •   SCROLL OR W/S POWER   •   Q/E YAW   •   X CUT   •   F RATES   •   K KEYBOARD   •   G GAMEPAD"
    if notice != "": alert.text = notice
    elif radio.interlock and not paused and mode == "manual":
        alert.text = "POWER LOCKED  /  return throttle to idle"
    drag.visible = radio.dragging and not paused and mode == "manual"
    if drag.visible:
        drag.position = radio.drag_start
        drag.stick = radio.stick
        drag.queue_redraw()

func show_weather(s, station, chase, zoom, label := ""):
    var w = s.wind
    var speed = Vector2(w[0], w[1]).length()
    conditions_label.text = "WIND CALM" if speed < .05 else "WIND %03d°  %.1f M/S" % [posmod(roundi(rad_to_deg(atan2(-w[1], -w[0]))), 360), speed]
    var view = label if label != "" else ("CHASE" if chase else ["THRESHOLD", "MIDFIELD", "FAR END", "CLOSE"][station])
    nameplate.text = nameplate.text.split("   /")[0] + "   /   " + view.to_upper() + ("" if is_equal_approx(zoom, 1.0) else "  %.1f×" % zoom)
    bar.view = label.to_lower() if label != "" else ("chase" if chase else "tower")
    if s.get("collision", "") != "": alert.text = str(s.collision).to_upper() + "  /  R to reset"


# ---------------------------------------------------------------- instruments
class Gauges extends Control:
    var state := {}
    var rpm_top := 10000.0
    var f_caps: Font
    var f_num: Font

    func _ready():
        f_caps = UI.font("hud_caps")
        f_num = UI.font("hud_number")

    func text(p: Vector2, s: String, size: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_CENTER, width := 120.0, font: Font = null):
        var f := font if font else f_caps
        var x := p.x - width * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else p.x
        draw_string_outline(f, Vector2(x, p.y), s, align, width, size, 4, SHADOW)
        draw_string(f, Vector2(x, p.y), s, align, width, size, color)

    func face(c: Vector2, r: float):
        draw_circle(c, r, FACE)
        draw_arc(c, r, 0, TAU, 96, RIM, 2.0, true)

    # Dial angle: value 0..1 maps clockwise from `start` over `sweep` radians
    # (angles measured from 12 o'clock).
    func at(c: Vector2, r: float, a: float) -> Vector2:
        return c + Vector2(sin(a), -cos(a)) * r

    func arc(c: Vector2, r: float, a0: float, a1: float, color: Color, w: float):
        draw_arc(c, r, a0 - PI * 0.5, a1 - PI * 0.5, 40, color, w, true)

    func needle(c: Vector2, r: float, a: float, w := 3.0, tail := 0.18):
        var tip := at(c, r, a)
        var back := at(c, -r * tail, a)
        draw_line(back, tip, Color(0, 0, 0, 0.35), w + 2.0, true)
        draw_line(back, tip, Color.WHITE, w, true)
        draw_circle(c, 5.5, Color.WHITE)

    func ticks(c: Vector2, r: float, a0: float, sweep: float, n: int, major_every: int, labels: Array, size := 12):
        for i in range(n + 1):
            var a := a0 + sweep * i / n
            var major := i % major_every == 0
            draw_line(at(c, r - (12.0 if major else 6.0), a), at(c, r - 2, a), TICK, 2.0 if major else 1.2, true)
            if major and labels.size() > i / major_every:
                var p := at(c, r - 26, a)
                text(p + Vector2(0, size * 0.38), str(labels[i / major_every]), size, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 50, f_num)

    func vbar(x: float, y: float, h: float, label: String):
        draw_rect(Rect2(x, y, 30, h), FACE)
        draw_rect(Rect2(x, y, 30, h), Color(1, 1, 1, 0.55), false, 1.0)
        text(Vector2(x + 15, y - 8), label, 11)

    func _draw():
        var s := state
        if s.is_empty(): return
        var perf_stall: float = s.get("stall_mps", 0.0)
        # ---- compass (top-left)
        var cc := Vector2(108, 118)
        face(cc, 78)
        var hdg := fposmod(rad_to_deg(s.get("psi", 0.0)), 360.0)
        for d in range(0, 360, 5):
            var a := deg_to_rad(d - hdg)
            var major := d % 30 == 0
            draw_line(at(cc, 78 - (11.0 if major else 5.0), a), at(cc, 76, a), TICK, 2.0 if major else 1.0, true)
            if major:
                var lab: String = {0:"N", 90:"E", 180:"S", 270:"W"}.get(d, str(d / 10))
                var big := d % 90 == 0
                text(at(cc, 56, a) + Vector2(0, 6), lab, 18 if big else 12, Color(0.45, 0.85, 1) if d == 0 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 40, UI.font("hud_heading") if big else f_num)
        draw_line(cc + Vector2(-9, 0), cc + Vector2(9, 0), Color.WHITE, 2.0, true)
        draw_line(cc + Vector2(0, -9), cc + Vector2(0, 9), Color.WHITE, 2.0, true)
        draw_colored_polygon(PackedVector2Array([cc + Vector2(-7, -86), cc + Vector2(7, -86), cc + Vector2(0, -76)]), Color.WHITE)
        draw_rect(Rect2(cc.x - 28, 22, 56, 22), Color(0.03, 0.06, 0.1, 0.9))
        draw_rect(Rect2(cc.x - 28, 22, 56, 22), Color(1, 1, 1, 0.8), false, 1.0)
        text(Vector2(cc.x, 39), "%03d°" % roundi(hdg) if roundi(hdg) < 360 else "000°", 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 56, f_num)

        # ---- airspeed (bottom-left), m/s
        var ac := Vector2(112, 606)
        var top := maxf(20.0, ceilf(maxf(perf_stall * 4.0, 25.0) / 5.0) * 5.0)
        face(ac, 86)
        var a0 := deg_to_rad(-150.0)
        var sweep := deg_to_rad(300.0)
        var green_hi := top * 0.72
        if perf_stall > 0:
            arc(ac, 80, a0 + sweep * perf_stall / top, a0 + sweep * green_hi / top, GREEN, 5.0)
            arc(ac, 80, a0 + sweep * green_hi / top, a0 + sweep * 0.94, YELLOW, 5.0)
            draw_line(at(ac, 70, a0 + sweep * 0.94), at(ac, 85, a0 + sweep * 0.94), RED, 3.0, true)
            draw_line(at(ac, 70, a0 + sweep * perf_stall / top), at(ac, 85, a0 + sweep * perf_stall / top), RED, 2.0, true)
        var labels := []
        for i in range(6): labels.append(roundi(top * i / 5.0))
        ticks(ac, 86, a0, sweep, 20, 4, labels)
        text(ac + Vector2(0, 34), "M/S", 10, Color(1, 1, 1, 0.75))
        needle(ac, 72, a0 + sweep * clampf(s.speed / top, 0.0, 1.02))
        text(Vector2(ac.x, 518), "AIRSPEED", 12)
        text(Vector2(ac.x, 712), "%.1f" % s.speed, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80, f_num)

        # ---- motor rpm
        var rc := Vector2(248, 648)
        rpm_top = maxf(rpm_top, ceilf(s.rpm * 1.1 / 5000.0) * 5000.0)
        face(rc, 46)
        var r0 := deg_to_rad(-135.0)
        var rs := deg_to_rad(270.0)
        arc(rc, 41, r0 + rs * 0.85, r0 + rs, RED, 4.0)
        var rl := []
        for i in range(6): rl.append(roundi(rpm_top * i / 5000.0))
        ticks(rc, 46, r0, rs, 10, 2, rl, 9)
        pass
        needle(rc, 38, r0 + rs * clampf(s.rpm / rpm_top, 0.0, 1.0), 2.5)
        text(Vector2(rc.x, 588), "RPM ×1000", 12)
        text(Vector2(rc.x, 712), "%d" % roundi(s.rpm), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80, f_num)

        # ---- battery bar
        var b: Dictionary = s.get("battery", {})
        var bx := 306.0
        var by := 606.0
        var bh := 92.0
        vbar(bx, by, bh, "BATTERY")
        var soc := 1.0 if b.is_empty() or b.get("unlimited", true) else float(b.soc)
        var col := GREEN if soc > 0.4 else (YELLOW if soc > 0.2 else RED)
        var fill := (bh - 6) * clampf(soc, 0, 1)
        draw_rect(Rect2(bx + 5, by + bh - 3 - fill, 20, fill), Color(col, 0.9))
        for i in range(1, 10):
            draw_line(Vector2(bx + 3, by + bh * i / 10.0), Vector2(bx + 27, by + bh * i / 10.0), Color(0.05, 0.1, 0.17, 0.8), 1.0)
        draw_line(Vector2(bx, by + bh * 0.8), Vector2(bx + 30, by + bh * 0.8), Color(RED, 0.9), 1.5)
        var btxt := "∞" if b.is_empty() or b.get("unlimited", true) else "%d%%" % roundi(soc * 100)
        text(Vector2(bx + 15, 712), btxt, 14, col if soc <= 0.2 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60, f_num)
        if not b.is_empty() and not b.get("unlimited", true) and b.get("minutes_left") != null:
            var left: float = b.minutes_left
            text(Vector2(bx + 15, by - 24), "%d:%02d" % [int(left), int(left * 60.0) % 60], 11, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 60, f_num)

        # ---- angle of attack segments
        var qx := 352.0
        vbar(qx, by, bh, "AOA")
        var stall: float = maxf(4.0, s.get("stall", 14.0))
        var lit := 0 if s.speed < 0.5 else clampi(int(ceil(s.alpha / stall * 10.0)), 0, 10)
        for i in range(10):
            var seg_col := GREEN if i < 6 else (YELLOW if i < 8 else RED)
            var on := i < lit
            draw_rect(Rect2(qx + 5, by + bh - 3 - (i + 1) * 8.6 + 1.5, 20, 7.1), Color(seg_col, 0.95) if on else Color(seg_col, 0.16))
        text(Vector2(qx + 15, 712), "—" if s.speed < 0.5 else "%.1f°" % s.alpha, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60, f_num)

        # ---- throttle and elevator (right)
        var tx := 900.0
        vbar(tx, by, bh, "THR")
        var thr: float = clampf(s.thr, 0, 1)
        draw_rect(Rect2(tx + 12, by + 6, 6, bh - 12), Color(1, 1, 1, 0.22))
        var ty := by + bh - 6 - (bh - 12) * thr
        draw_rect(Rect2(tx + 4, ty - 3, 22, 6), Color.WHITE)
        text(Vector2(tx + 15, 712), "%d%%" % roundi(thr * 100), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60, f_num)
        var ex := 946.0
        vbar(ex, by, bh, "ELEV")
        text(Vector2(ex + 15, by + 14), "UP", 8, Color(1, 1, 1, 0.7))
        text(Vector2(ex + 15, by + bh - 6), "DN", 8, Color(1, 1, 1, 0.7))
        draw_line(Vector2(ex + 6, by + bh * 0.5), Vector2(ex + 24, by + bh * 0.5), Color(1, 1, 1, 0.45), 1.0)
        var ele: float = clampf(-s.get("ele", 0.0) / deg_to_rad(25.0), -1, 1)
        var ey := by + bh * 0.5 - ele * (bh * 0.5 - 18)
        draw_colored_polygon(PackedVector2Array([Vector2(ex + 24, ey - 5), Vector2(ex + 24, ey + 5), Vector2(ex + 14, ey)]), GREEN)
        text(Vector2(ex + 15, 712), "%+.0f°" % rad_to_deg(-s.get("ele", 0.0)), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60, f_num)

        # ---- vertical speed, m/s
        var vc := Vector2(1036, 648)
        face(vc, 46)
        var vtop := 5.0
        var v0 := deg_to_rad(-90.0)
        for i in range(-5, 6):
            var a := deg_to_rad(-90.0 - 16.0 * i)
            var major := i % 5 == 0 or i == 0
            draw_line(at(vc, 46 - (9.0 if major else 5.0), a), at(vc, 44, a), TICK, 1.6 if major else 1.0, true)
        text(at(vc, 30, deg_to_rad(-90)) + Vector2(0, 4), "0", 10, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 20, f_num)
        text(at(vc, 30, deg_to_rad(-170)) + Vector2(2, 4), "5", 10, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 20, f_num)
        text(at(vc, 30, deg_to_rad(-10)) + Vector2(2, 4), "5", 10, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 20, f_num)
        text(vc + Vector2(-14, -10), "UP", 8, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 30)
        text(vc + Vector2(-14, 18), "DN", 8, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 30)
        var vs: float = s.get("vs", 0.0)
        needle(vc, 38, v0 - deg_to_rad(16.0) * clampf(vs, -vtop, vtop), 2.5)
        text(Vector2(vc.x, 588), "V.SPEED", 12)
        text(Vector2(vc.x, 712), "%+.1f" % vs, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 80, f_num)

        # ---- height above ground, m (one turn = 100 m)
        var hc := Vector2(1168, 606)
        face(hc, 86)
        var hl := []
        for i in range(10): hl.append(i)
        ticks(hc, 86, 0.0, TAU * 0.9, 45, 5, hl)
        var h: float = maxf(0.0, s.alt_m)
        text(hc + Vector2(0, 32), "×10 M", 10, Color(1, 1, 1, 0.75))
        needle(hc, 46, TAU * fposmod(h, 1000.0) / 1000.0, 4.0, 0.1)
        needle(hc, 74, TAU * fposmod(h, 100.0) / 100.0, 2.5)
        text(Vector2(hc.x, 518), "HEIGHT AGL", 12)
        text(Vector2(hc.x, 712), "%.1f M" % h, 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 90, f_num)


# ---------------------------------------------------------------- toolbar
class Toolbar extends Control:
    const ITEMS = [
        ["hangar", "HANGAR  (ESC)", KEY_H],
        ["chase", "CHASE CAMERA  (C)", KEY_C],
        ["onboard", "ONBOARD CAMERA  (B)", KEY_B],
        ["orbit", "ORBIT CAMERA  (O)", KEY_O],
        ["tower", "GROUND VIEW  (V)", KEY_V],
        ["controls", "CONTROLS  (F1)", KEY_F1],
        ["weather", "WEATHER  (F2)", KEY_F2],
        ["smoke", "SMOKE  (T)", KEY_T],
        ["pause", "PAUSE  (P)", KEY_P],
    ]
    const TILE := 46.0
    const GAP := 8.0
    var shown := 0.0
    var hover := -1
    var view := "chase"
    var chase := true
    var paused := false
    var start_ms := 0

    func _ready():
        start_ms = Time.get_ticks_msec()

    func origin() -> float:
        return 640.0 - (ITEMS.size() * (TILE + GAP) - GAP) * 0.5

    func rect(i: int) -> Rect2:
        return Rect2(origin() + i * (TILE + GAP), 30, TILE, TILE)

    func key_at(event: InputEvent) -> int:
        if shown < 0.5 or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
            return -1
        for i in ITEMS.size():
            if rect(i).has_point(event.position): return ITEMS[i][2]
        return -1

    # Shows while the mouse is near the top (and for 4 s after start). Opacity
    # only, 150 ms: it is seen many times a flight, so it never slides.
    func _process(delta):
        var m := get_viewport().get_mouse_position()
        var want := m.y < 110.0 or Time.get_ticks_msec() - start_ms < 4000
        var target := 1.0 if want else 0.0
        var step: float = delta / 0.15
        var was := shown
        shown = move_toward(shown, target, step)
        var h := -1
        if shown > 0.5:
            for i in ITEMS.size():
                if rect(i).has_point(m): h = i
        if h != hover or not is_equal_approx(was, shown):
            hover = h
            queue_redraw()

    func active(id: String) -> bool:
        if id == "pause": return paused
        return id == view

    func _draw():
        if shown <= 0.0: return
        var a := shown
        var x0 := origin() - 24
        var x1 := origin() + ITEMS.size() * (TILE + GAP) - GAP + 24
        draw_line(Vector2(x0, 14), Vector2(x1, 14), Color(1, 1, 1, 0.55 * a), 1.5, true)
        draw_colored_polygon(PackedVector2Array([Vector2(632, 14), Vector2(648, 14), Vector2(640, 6)]), Color(1, 1, 1, 0.85 * a))
        for i in ITEMS.size():
            var r := rect(i)
            var on := active(ITEMS[i][0])
            var bg := Color(1, 1, 1, 0.95 * a) if on else Color(BLUE, (0.92 if i == hover else 0.78) * a)
            draw_style_box(tile(bg), r)
            icon(ITEMS[i][0], r.get_center(), Color(BLUE.darkened(0.1), a) if on else Color(1, 1, 1, a))
        if hover >= 0:
            var r := rect(hover)
            var label: String = ITEMS[hover][1]
            var f := UI.font("hud_caps")
            var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 20
            var box := Rect2(r.get_center().x - w * 0.5, r.end.y + 12, w, 24)
            draw_colored_polygon(PackedVector2Array([Vector2(r.get_center().x - 6, r.end.y + 5), Vector2(r.get_center().x + 6, r.end.y + 5), Vector2(r.get_center().x, r.end.y + 11)]), Color(1, 1, 1, a))
            draw_style_box(tile(Color(0.55, 0.68, 0.82, 0.92 * a), 3, Color(1, 1, 1, 0.8 * a)), box)
            draw_string(f, box.position + Vector2(10, 17), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, a))

    func tile(color: Color, radius := 6, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = color
        sb.set_corner_radius_all(radius)
        if border.a > 0:
            sb.set_border_width_all(1)
            sb.border_color = border
        sb.anti_aliasing_size = 0.8
        return sb

    # Simple line icons, 24 px.
    func icon(id: String, c: Vector2, col: Color):
        var w := 2.2
        match id:
            "hangar":
                draw_polyline(PackedVector2Array([c + Vector2(-11, 10), c + Vector2(-11, -2), c + Vector2(0, -10), c + Vector2(11, -2), c + Vector2(11, 10)]), col, w, true)
                draw_rect(Rect2(c + Vector2(-5, 2), Vector2(10, 8)), col, false, w)
            "chase":
                draw_rect(Rect2(c + Vector2(-12, -7), Vector2(16, 14)), col)
                draw_colored_polygon(PackedVector2Array([c + Vector2(5, -1), c + Vector2(12, -6), c + Vector2(12, 6), c + Vector2(5, 1)]), col)
            "onboard":
                draw_line(c + Vector2(-12, 1), c + Vector2(12, 1), col, w, true)
                draw_line(c + Vector2(0, -8), c + Vector2(0, 10), col, w, true)
                draw_line(c + Vector2(-5, 9), c + Vector2(5, 9), col, w, true)
                draw_arc(c + Vector2(0, -2), 4, PI, TAU, 12, col, w, true)
            "orbit":
                draw_arc(c, 10, deg_to_rad(-60), deg_to_rad(230), 30, col, w, true)
                draw_colored_polygon(PackedVector2Array([c + Vector2(5, -12), c + Vector2(11, -6), c + Vector2(4, -4)]), col)
                draw_circle(c, 3, col)
            "tower":
                draw_line(c + Vector2(0, -4), c + Vector2(0, 11), col, w, true)
                draw_line(c + Vector2(-6, 11), c + Vector2(6, 11), col, w, true)
                draw_rect(Rect2(c + Vector2(-7, -11), Vector2(14, 7)), col, false, w)
            "controls":
                draw_style_box(tile(Color(0, 0, 0, 0), 7, col), Rect2(c + Vector2(-13, -7), Vector2(26, 14)))
                draw_line(c + Vector2(-8, 0), c + Vector2(-2, 0), col, w, true)
                draw_line(c + Vector2(-5, -3), c + Vector2(-5, 3), col, w, true)
                draw_circle(c + Vector2(5, -2), 1.8, col)
                draw_circle(c + Vector2(8, 2), 1.8, col)
            "weather":
                draw_arc(c + Vector2(-5, 2), 6, PI * 0.5, PI * 1.5, 12, col, w, true)
                draw_arc(c + Vector2(1, -2), 7, PI, TAU, 14, col, w, true)
                draw_arc(c + Vector2(7, 3), 5, -PI * 0.5, PI * 0.5, 12, col, w, true)
                draw_line(c + Vector2(-5, 8), c + Vector2(7, 8), col, w, true)
            "smoke":
                for k in range(3):
                    var y := -7.0 + k * 7.0
                    draw_polyline(PackedVector2Array([c + Vector2(-11, y), c + Vector2(-5, y - 3), c + Vector2(1, y), c + Vector2(7, y - 3), c + Vector2(11, y)]), col, 2.0, true)
            "pause":
                draw_rect(Rect2(c + Vector2(-7, -9), Vector2(5, 18)), col)
                draw_rect(Rect2(c + Vector2(2, -9), Vector2(5, 18)), col)
