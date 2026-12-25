extends "res://scripts/setup.gd"
# Aircraft builder (v1.3). Edits a copy of a reference or saved design, shows
# quick estimates as you type, regenerates the 3D model in the background and
# runs the full aerodynamic build through the bundled Python builder
# (design_cli.py, which reuses designer.py's validation and publishing).

signal closed
signal fly_design(name: String)
signal ui_click

const FOILS = ["naca2412", "naca2415", "naca4412", "naca4415", "naca2410", "naca6409", "naca0012", "naca0009"]
const TAIL_FOILS = ["naca0009", "naca0010", "naca0012"]
const TABS = ["Wing", "Tail", "Body", "Power", "Weight", "Paint"]
const PANEL_W := 430.0

var python := ""
var root_dir := ""
var library := {}
var base := "aeroscout_s2"
var doc := {}
var tab := "Wing"
var job := {}
var queued_preview := false
var dirty_at := -1.0
var built := {}
var status: Label
var stats: Label
var results: Label
var notes: Label
var name_edit: LineEdit
var rows_box: VBoxContainer
var tab_buttons := {}
var build_button: Button
var fly_button: Button
var view: SubViewport
var holder: Node3D
var cam: Camera3D
var orbit := Vector2(2.4, 0.42)
var distance := 2.2
var dragging := false
var floor_node: MeshInstance3D

func _ready():
    layer = 12
    visible = false
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--python="): python = arg.trim_prefix("--python=")
    root_dir = ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
    if python == "": python = find_python()

func find_python() -> String:
    for p in ["runtime/python/python.exe", "runtime/python/bin/python3", "runtime/python/python3"]:
        var f := root_dir.path_join(p)
        if FileAccess.file_exists(f): return f
    return "python3" if OS.get_name() != "Windows" else "python"

# ------------------------------------------------------------------ opening
func open_designer(from_model: String):
    visible = true
    base = from_model
    built = {}
    build_ui()
    status.text = "Loading designs"
    run_job("library", {}, func(r):
        if not r.ok:
            status.text = "Builder unavailable: " + str(r.error)
            return
        library = r.library
        start_from(base if library.has(base) else "aeroscout_s2"))

func start_from(key: String):
    base = key
    doc = library[key].duplicate(true)
    if not str(doc.plane.name).begins_with("studio_"):
        doc.plane.name = unique_name("studio_my_" + str(doc.plane.name).split("_")[0])
    doc.plane.erase("comment")
    if not doc.plane.has("colors"): doc.plane["colors"] = {"primary": "#EEEEEE", "accent": "#2525C9"}
    name_edit.text = display_name(doc.plane.name)
    built = {}
    show_tab(tab)
    refresh_estimates()
    request_preview(0.0)

func unique_name(n: String) -> String:
    var out := n
    var i := 2
    while library.has(out):
        out = "%s_%d" % [n, i]
        i += 1
    return out

static func display_name(id: String) -> String:
    var s := id.trim_prefix("studio_").replace("_", " ")
    return s.substr(0, 1).to_upper() + s.substr(1)

static func slug(text: String) -> String:
    var out := ""
    for ch in text.strip_edges().to_lower():
        if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): out += ch
        elif out != "" and not out.ends_with("_"): out += "_"
    out = out.trim_suffix("_").left(32)
    return "studio_" + (out if out != "" else "design")

# ------------------------------------------------------------------ layout
func build_ui():
    if body:
        body.hide()
        body.queue_free()
    body = Control.new()
    body.size = Vector2(1280, 720)
    add_child(body)
    block(0, 0, 1280, 720, "101113")
    # Preview, right of the panel.
    var holder_ui := SubViewportContainer.new()
    holder_ui.stretch = true
    put(holder_ui, PANEL_W, 64, 1280 - PANEL_W, 470)
    view = SubViewport.new()
    view.own_world_3d = true
    view.msaa_3d = Viewport.MSAA_4X
    holder_ui.add_child(view)
    holder_ui.gui_input.connect(preview_input)
    make_stage()
    # Top bar.
    block(0, 0, 1280, 64, "101113")
    block(0, 63, 1280, 1, "2e3136")
    label_at(24, 18, 220, "Aircraft builder", 22, Color.WHITE)
    label_at(236, 24, 70, "Name", 14, SOFT)
    name_edit = LineEdit.new()
    name_edit.max_length = 28
    field_skin(name_edit)
    put(name_edit, 282, 14, 200, 36)
    name_edit.text_changed.connect(func(t): doc.plane.name = slug(t); built = {}; update_buttons())
    label_at(500, 24, 90, "Start from", 14, SOFT)
    var keys := library.keys()
    if keys.is_empty(): keys = [base]
    pick(584, 14, 220, keys.map(func(k): return "AeroScout S2 (reference)" if k == "aeroscout_s2" else ("Rascal 110 (reference)" if k == "rascal" else display_name(k))),
        maxi(0, keys.find(base)), func(i): start_from(keys[i]))
    button(906, 14, 100, "Back", func(): close())
    build_button = button(1014, 14, 116, "Build", func(): build_design(false))
    fly_button = button(1138, 14, 118, "Build and fly", func(): build_design(true), true)
    # Left panel.
    block(0, 64, PANEL_W, 656, "1a1c1f")
    block(PANEL_W - 1, 64, 1, 656, "2e3136")
    var x := 24.0
    for t in TABS:
        var b := Button.new()
        b.flat = true
        b.text = t
        b.focus_mode = Control.FOCUS_NONE
        b.add_theme_font_override("font", font("heading"))
        b.add_theme_font_size_override("font_size", 15)
        b.pressed.connect(func(): ui_click.emit(); show_tab(t))
        put(b, x, 78, 62, 34)
        tab_buttons[t] = b
        x += 64
    block(24, 113, PANEL_W - 48, 1, "2e3136")
    var scroll := ScrollContainer.new()
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    put(scroll, 24, 124, PANEL_W - 36, 580)
    rows_box = VBoxContainer.new()
    rows_box.custom_minimum_size.x = PANEL_W - 60
    rows_box.add_theme_constant_override("separation", 6)
    scroll.add_child(rows_box)
    # Numbers under the preview.
    block(PANEL_W, 534, 1280 - PANEL_W, 1, "2e3136")
    label_at(PANEL_W + 28, 548, 300, "Quick estimates", 14, SOFT)
    stats = label_at(PANEL_W + 28, 572, 380, "", 15, FG)
    stats.size.y = 130
    label_at(PANEL_W + 440, 548, 300, "Builder results", 14, SOFT)
    results = label_at(PANEL_W + 440, 572, 380, "Press Build to run the aerodynamics.", 15, FG)
    results.size.y = 130
    notes = label_at(PANEL_W + 28, 686, 800, "", 13, AMBER)
    status = label_at(PANEL_W + 28, 76, 600, "", 13, SOFT)
    status.add_theme_constant_override("outline_size", 4)
    status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
    for l in [stats, results]:
        l.clip_text = false
        l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    update_buttons()

func field_skin(e: LineEdit):
    var s := StyleBoxFlat.new()
    s.bg_color = Color("25282c")
    s.set_border_width_all(1)
    s.border_color = Color("3a3e44")
    s.set_corner_radius_all(2)
    s.content_margin_left = 10
    s.content_margin_right = 8
    var f := s.duplicate()
    f.border_color = Color("dfff53")
    e.add_theme_stylebox_override("normal", s)
    e.add_theme_stylebox_override("focus", f)
    e.add_theme_font_override("font", font("body"))
    e.add_theme_font_size_override("font_size", 15)
    e.add_theme_color_override("font_color", FG)

func update_buttons():
    if not build_button: return
    var busy: bool = not job.is_empty() and job.action == "build"
    build_button.disabled = busy or doc.is_empty()
    fly_button.disabled = busy or doc.is_empty()

# ------------------------------------------------------------------ fields
# [label, path, min, max, step, unit, scale]. Values are stored in SI; scale
# converts to what is shown (grams, inches).
func fields_for(t: String) -> Array:
    match t:
        "Wing": return [
            ["Airfoil", ["wing", "airfoil"], FOILS],
            ["Span", ["wing", "span"], 0.3, 4.0, 0.005, "m"],
            ["Root chord", ["wing", "root_chord"], 0.04, 0.8, 0.005, "m"],
            ["Tip chord", ["wing", "tip_chord"], 0.02, 0.8, 0.005, "m"],
            ["Sweep", ["wing", "sweep_le_deg"], -10.0, 40.0, 0.5, "°"],
            ["Dihedral", ["wing", "dihedral_deg"], -5.0, 15.0, 0.5, "°"],
            ["Incidence", ["wing", "incidence_deg"], -3.0, 8.0, 0.25, "°"],
            ["Tip twist", ["wing", "twist_tip_deg"], -6.0, 3.0, 0.25, "°"],
            ["Distance from nose", ["wing", "position_le", 0], 0.0, 2.0, 0.005, "m"],
            ["Height on fuselage", ["wing", "position_le", 2], -0.3, 0.3, 0.005, "m"],
            ["Aileron start", ["wing", "aileron", "span_start"], 0.0, 0.9, 0.01, "of half span"],
            ["Aileron end", ["wing", "aileron", "span_end"], 0.1, 1.0, 0.01, "of half span"],
            ["Aileron chord", ["wing", "aileron", "chord_frac"], 0.1, 0.5, 0.01, "of chord"],
            ["Aileron throw", ["wing", "aileron", "max_deflection_deg"], 5.0, 40.0, 1.0, "°"]]
        "Tail": return [
            ["Horizontal tail", null],
            ["Airfoil", ["htail", "airfoil"], TAIL_FOILS],
            ["Span", ["htail", "span"], 0.1, 1.5, 0.005, "m"],
            ["Root chord", ["htail", "root_chord"], 0.03, 0.5, 0.005, "m"],
            ["Tip chord", ["htail", "tip_chord"], 0.02, 0.5, 0.005, "m"],
            ["Distance from nose", ["htail", "position_le", 0], 0.2, 3.0, 0.005, "m"],
            ["Elevator chord", ["htail", "elevator", "chord_frac"], 0.15, 0.6, 0.01, "of chord"],
            ["Elevator throw", ["htail", "elevator", "max_deflection_deg"], 5.0, 40.0, 1.0, "°"],
            ["Vertical tail", null],
            ["Height", ["vtail", "height"], 0.05, 0.8, 0.005, "m"],
            ["Root chord", ["vtail", "root_chord"], 0.03, 0.5, 0.005, "m"],
            ["Tip chord", ["vtail", "tip_chord"], 0.02, 0.5, 0.005, "m"],
            ["Sweep", ["vtail", "sweep_le_deg"], 0.0, 50.0, 1.0, "°"],
            ["Distance from nose", ["vtail", "position_le", 0], 0.2, 3.0, 0.005, "m"],
            ["Rudder chord", ["vtail", "rudder", "chord_frac"], 0.15, 0.6, 0.01, "of chord"]]
        "Body": return [
            ["Fuselage length", ["fuselage", "length"], 0.3, 3.0, 0.005, "m"],
            ["Width", ["fuselage", "max_width"], 0.03, 0.5, 0.005, "m"],
            ["Height", ["fuselage", "max_height"], 0.03, 0.5, 0.005, "m"],
            ["Cruise speed for analysis", ["speed"], 6.0, 40.0, 0.5, "m/s"]]
        "Power": return [
            ["Motor power", ["propulsion", "motor_power_w"], 20.0, 4000.0, 5.0, "W"],
            ["Propeller diameter", ["propulsion", "prop_diameter_m"], 3.0, 24.0, 0.5, "in", 39.3701],
            ["Propeller pitch", ["propulsion", "prop_pitch_m"], 2.0, 16.0, 0.5, "in", 39.3701],
            ["Motor distance from nose", ["propulsion", "position", 0], 0.0, 2.0, 0.005, "m"],
            ["Motor height", ["propulsion", "position", 2], -0.3, 0.4, 0.005, "m"]]
        "Weight":
            var out := []
            for i in doc.plane.components.size():
                var c: Dictionary = doc.plane.components[i]
                out.append([str(c.name).replace("_", " ").capitalize(), ["components", i, "mass"], 1.0, 20000.0, 1.0, "g", 1000.0])
            out.append(["The builder moves the battery to put the CG at a quarter of the mean chord.", null])
            return out
        "Paint": return [
            ["Main colour", ["colors", "primary"], "color"],
            ["Trim colour", ["colors", "accent"], "color"]]
    return []

func show_tab(t: String):
    tab = t
    for k in tab_buttons:
        var on: bool = k == t
        tab_buttons[k].add_theme_color_override("font_color", Color.WHITE if on else SOFT)
        tab_buttons[k].add_theme_color_override("font_hover_color", Color.WHITE)
    for c in rows_box.get_children(): c.queue_free()
    if doc.is_empty(): return
    for f in fields_for(t): rows_box.add_child(make_row(f))

func get_at(path: Array):
    var node = doc if path[0] == "speed" else doc.plane
    for k in path:
        if path[0] == "speed": return doc.speed
        node = node[k]
    return node

func set_at(path: Array, value):
    if path[0] == "speed":
        doc.speed = value
        return
    var node = doc.plane
    for i in path.size() - 1: node = node[path[i]]
    node[path[-1]] = value

func make_row(f: Array) -> Control:
    var row := Control.new()
    row.custom_minimum_size = Vector2(PANEL_W - 60, 36)
    var title := Label.new()
    title.text = f[0]
    title.add_theme_font_override("font", font("body"))
    title.add_theme_font_size_override("font_size", 15)
    title.add_theme_color_override("font_color", FG)
    title.position = Vector2(0, 7)
    title.size = Vector2(200, 24)
    row.add_child(title)
    if f[1] == null:
        # Section heading or note.
        if f[0].length() > 30:
            title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
            title.size = Vector2(PANEL_W - 70, 60)
            title.add_theme_color_override("font_color", SOFT)
            title.add_theme_font_size_override("font_size", 13)
            row.custom_minimum_size.y = 64
        else:
            title.add_theme_font_override("font", font("heading"))
            title.position.y = 12
            row.custom_minimum_size.y = 42
        return row
    var path: Array = f[1]
    if f[2] is Array:
        var opt := OptionButton.new()
        skin(opt)
        var items: Array = f[2].duplicate()
        var now := str(get_at(path)).to_lower()
        if now not in items: items.append(now)
        for it in items: opt.add_item(it.to_upper().replace("NACA", "NACA "))
        opt.select(items.find(now))
        opt.item_selected.connect(func(i): set_at(path, items[i]); changed_value())
        opt.position = Vector2(200, 0)
        opt.size = Vector2(170, 34)
        row.add_child(opt)
        return row
    if f[2] is String:
        var pickc := ColorPickerButton.new()
        pickc.color = Color(str(get_at(path)))
        pickc.edit_alpha = false
        pickc.position = Vector2(200, 0)
        pickc.size = Vector2(170, 34)
        pickc.color_changed.connect(func(c): set_at(path, "#" + c.to_html(false).to_upper()); changed_value())
        row.add_child(pickc)
        return row
    var scale: float = f[6] if f.size() > 6 else 1.0
    var spin := SpinBox.new()
    spin.min_value = f[2]
    spin.max_value = f[3]
    spin.step = f[4]
    spin.custom_arrow_step = f[4]
    spin.select_all_on_focus = true
    spin.value = float(get_at(path)) * scale
    spin.alignment = HORIZONTAL_ALIGNMENT_RIGHT
    field_skin(spin.get_line_edit())
    spin.position = Vector2(200, 0)
    spin.size = Vector2(110, 34)
    spin.value_changed.connect(func(v): set_at(path, v / scale); changed_value())
    row.add_child(spin)
    var unit := Label.new()
    unit.text = f[5]
    unit.add_theme_font_override("font", font("body"))
    unit.add_theme_font_size_override("font_size", 13)
    unit.add_theme_color_override("font_color", SOFT)
    unit.position = Vector2(318, 8)
    unit.size = Vector2(80, 24)
    unit.clip_text = true
    row.add_child(unit)
    return row

func changed_value():
    built = {}
    results.text = "Changed since the last build. Press Build to run the aerodynamics."
    refresh_estimates()
    request_preview(0.9)

# ------------------------------------------------------------------ estimates
func refresh_estimates():
    if doc.is_empty(): return
    var p: Dictionary = doc.plane
    var w: Dictionary = p.wing
    var area: float = w.span * (w.root_chord + w.tip_chord) * 0.5
    var ar: float = w.span * w.span / area
    var mac: float = (2.0 / 3.0) * (w.root_chord + w.tip_chord - w.root_chord * w.tip_chord / (w.root_chord + w.tip_chord))
    var mass := 0.0
    for c in p.components: mass += float(c.mass)
    var h: Dictionary = p.htail
    var v: Dictionary = p.vtail
    var sh: float = h.span * (h.root_chord + h.tip_chord) * 0.5
    var sv: float = v.height * (v.root_chord + v.tip_chord) * 0.5
    var arm: float = (h.position_le[0] + 0.25 * (h.root_chord + h.tip_chord) * 0.5) - (w.position_le[0] + 0.25 * mac)
    var vh: float = sh * arm / (area * mac)
    var vv: float = sv * arm / (area * w.span)
    var stall := sqrt(2.0 * mass * 9.81 / (1.225 * area * 1.1))
    var loading := mass * 1000.0 / (area * 100.0)
    stats.text = "Wing area  %.1f dm²     Aspect ratio  %.1f\nMass  %d g     Wing loading  %.1f g/dm²\nTail volume  %.2f horizontal,  %.3f vertical\nPower  %d W/kg     Rough stall  %.1f m/s" % [
        area * 100.0, ar, roundi(mass * 1000.0), loading, vh, vv, roundi(p.propulsion.motor_power_w / maxf(mass, 0.01)), stall]
    var warn := []
    if vh < 0.3: warn.append("small horizontal tail")
    if vv < 0.015: warn.append("small fin")
    if w.tip_chord > w.root_chord: warn.append("tip chord larger than root")
    if loading > 120: warn.append("very high wing loading")
    if p.propulsion.motor_power_w / maxf(mass, 0.01) < 80: warn.append("low power for its weight")
    notes.text = ("Check: " + ", ".join(warn) + ".") if warn else ""

# ------------------------------------------------------------------ jobs
func run_job(action: String, payload: Dictionary, done: Callable):
    var dir := root_dir.path_join("designs/.jobs")
    DirAccess.make_dir_recursive_absolute(dir)
    var stamp := str(Time.get_ticks_usec())
    var req := dir.path_join("%s_%s.json" % [action, stamp])
    var res := dir.path_join("%s_%s.out.json" % [action, stamp])
    var f := FileAccess.open(req, FileAccess.WRITE)
    f.store_string(JSON.stringify(payload))
    f.close()
    # The bundled interpreter ignores the user's PYTHON* settings and site folder.
    var isolate: Array = ["-E", "-s"] if python.replace("\\", "/").contains("runtime/python") else []
    var pid := OS.create_process(python, isolate + [root_dir.path_join("design_cli.py"), action, req, res])
    if pid <= 0:
        done.call({"ok": false, "error": "could not start Python (" + python + ")"})
        return
    job = {"pid": pid, "req": req, "res": res, "done": done, "action": action, "start": Time.get_ticks_msec(), "gone": -1}
    update_buttons()

func _process(_delta):
    if not visible: return
    var now := Time.get_ticks_msec()
    if not job.is_empty():
        var secs: float = (now - job.start) / 1000.0
        if job.action == "build": status.text = "Building aerodynamics and flight model   %d s" % int(secs)
        elif job.action == "preview": status.text = "Updating 3D model"
        if FileAccess.file_exists(job.res):
            var parsed = JSON.parse_string(FileAccess.get_file_as_string(job.res))
            finish(parsed if parsed is Dictionary else {"ok": false, "error": "unreadable builder result"})
        elif not OS.is_process_running(job.pid):
            if job.gone < 0: job.gone = now
            elif now - job.gone > 1500: finish({"ok": false, "error": "the builder stopped. See designs/.jobs and logs."})
    elif queued_preview and dirty_at >= 0 and now >= dirty_at:
        queued_preview = false
        start_preview()
    if not dragging and holder and holder.get_child_count() > 0:
        orbit.x += _delta * 0.12
        place_camera()

func finish(r: Dictionary):
    var done: Callable = job.done
    DirAccess.remove_absolute(job.req)
    DirAccess.remove_absolute(job.res)
    job = {}
    status.text = ""
    update_buttons()
    done.call(r)

func request_preview(delay: float):
    queued_preview = true
    dirty_at = Time.get_ticks_msec() + int(delay * 1000.0)

func start_preview():
    if not job.is_empty():
        queued_preview = true
        return
    var payload := doc.duplicate(true)
    payload.plane.name = "studio_preview"
    run_job("preview", payload, func(r):
        if r.ok: show_model(r.glb)
        else: status.text = "Model not updated: " + str(r.error))

func build_design(and_fly: bool):
    if doc.is_empty() or not job.is_empty(): return
    ui_click.emit()
    doc.plane.name = slug(name_edit.text)
    if doc.plane.name in ["studio_preview"]: doc.plane.name = "studio_design"
    results.text = "Building. This takes about 10 to 30 seconds."
    run_job("build", doc.duplicate(true), func(r):
        if not r.ok:
            results.text = "Build failed: " + str(r.error)
            return
        built = r
        library[r.name] = doc.duplicate(true)
        var pf: Dictionary = r.perf
        var cg: float = r.mass.get("fraction_mac", 0.25) * 100.0
        results.text = "Stall  %.1f m/s     Best L/D  %.1f\nStatic margin  %.1f%% MAC     CG  %.1f%% MAC\nThrust to weight  %.2f     Top speed  %s\nSaved as %s" % [
            pf.stall_mps, pf.best_ld, pf.static_margin_pct, cg, r.thrust_ratio,
            "%.0f m/s" % r.top_speed if r.top_speed != null else "not found", display_name(r.name)]
        notes.text = " ".join(r.notes) if r.notes else notes.text
        if and_fly: fly_design.emit(r.name))

func close():
    ui_click.emit()
    visible = false
    closed.emit()

func _unhandled_key_input(event):
    if visible and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
        close()
        get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ preview
func make_stage():
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_COLOR
    e.background_color = Color("25282c")
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color("c8d0da")
    e.ambient_light_energy = 0.55
    e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.environment = e
    view.add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55, -35, 0)
    sun.light_energy = 1.25
    view.add_child(sun)
    var fill := DirectionalLight3D.new()
    fill.rotation_degrees = Vector3(-20, 150, 0)
    fill.light_energy = 0.35
    view.add_child(fill)
    floor_node = MeshInstance3D.new()
    var floor_mesh := floor_node
    var disc := CylinderMesh.new()
    disc.top_radius = 1.0
    disc.bottom_radius = 1.0
    disc.height = 0.002
    floor_mesh.mesh = disc
    var m := StandardMaterial3D.new()
    m.albedo_color = Color("2a2d31")
    m.roughness = 1.0
    floor_mesh.material_override = m
    view.add_child(floor_mesh)
    holder = Node3D.new()
    view.add_child(holder)
    cam = Camera3D.new()
    cam.fov = 35
    view.add_child(cam)
    place_camera()

func place_camera():
    if not cam: return
    var dir := Vector3(cos(orbit.y) * sin(orbit.x), sin(orbit.y), cos(orbit.y) * cos(orbit.x))
    cam.position = dir * distance
    cam.look_at(Vector3.ZERO)

func show_model(path: String):
    var gdoc := GLTFDocument.new()
    var state := GLTFState.new()
    if gdoc.append_from_file(path, state) != OK: return
    var scene := gdoc.generate_scene(state)
    if not scene: return
    for c in holder.get_children(): c.queue_free()
    holder.add_child(scene)
    var meshes := []
    for mi in scene.find_children("*", "ImporterMeshInstance3D", true, false):
        var inst := MeshInstance3D.new()
        inst.mesh = mi.mesh.get_mesh()
        inst.transform = mi.transform
        mi.get_parent().add_child(inst)
        mi.queue_free()
        meshes.append(inst)
    if meshes.is_empty():
        meshes = scene.find_children("*", "MeshInstance3D", true, false)
    # Same axes as the flight scene: structural x aft, y right, z up.
    scene.basis = Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP)
    var box := AABB()
    for k in meshes.size():
        var inst: MeshInstance3D = meshes[k]
        if inst.mesh == null: continue
        var b: AABB = inst.global_transform * inst.mesh.get_aabb()
        box = b if k == 0 else box.merge(b)
    var size := maxf(box.size.x, maxf(box.size.y, box.size.z))
    scene.position = -box.get_center()
    floor_node.position.y = -box.size.y * 0.5 - 0.01
    floor_node.scale = Vector3.ONE * maxf(0.3, size * 0.42)
    distance = maxf(0.6, size * 1.25)
    place_camera()

func preview_input(event: InputEvent):
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT: dragging = event.pressed
        if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed: distance = maxf(0.5, distance * 0.9)
        if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed: distance = minf(12.0, distance * 1.1)
        place_camera()
    if event is InputEventMouseMotion and dragging:
        orbit.x -= event.relative.x * 0.008
        orbit.y = clampf(orbit.y + event.relative.y * 0.006, -0.2, 1.4)
        place_camera()
