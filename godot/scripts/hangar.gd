extends "res://scripts/setup.gd"
# v0.8a hangar and pause menu. Opening it pauses input; nothing here touches
# the throttle or stick axes. All choices apply only through the buttons.
signal resume_flight
signal fly(model: String, case_name: String, preset: int)
signal settings_changed(values: Dictionary)
signal quit_app
signal to_launcher
signal ui_click
signal show_report

const CASES = ["manual","takeoff","cruise","landing","loop","barrel_roll"]
const CASE_NAMES = ["Manual on runway","Takeoff demo","Cruise demo","Landing demo","Loop demo","Barrel roll demo"]
var models: Array = []
var choice := {}
var prefs := {}
var presets = JSON.parse_string(FileAccess.get_file_as_string("res://field.json")).presets
var summary: Label
var preview: Label

static func installed() -> Array:
    # Same rule as the host: a folder with matching XML, GLB and hinges.
    var out := []
    var root := "res://jsbsim_root/aircraft/"
    var dir := DirAccess.open(root)
    if dir == null: return out
    for name in dir.get_directories():
        var base := root+name+"/"+name
        if FileAccess.file_exists(base+".xml") and FileAccess.file_exists(base+".glb") and FileAccess.file_exists(root+name+"/hinges.json"):
            out.append(name)
    out.sort()
    return out

static func pretty(model: String) -> String:
    if model in ["aeroscout_s2","rascal"]: return {"aeroscout_s2":"AeroScout S 2","rascal":"Rascal 110"}[model]
    var s := model.trim_prefix("studio_").replace("_"," ")
    return s.substr(0,1).to_upper()+s.substr(1)

func open_hangar(model: String, case_name: String, preset: int, values: Dictionary, stats: Dictionary):
    models = installed()
    if model not in models: models.append(model)
    choice = {"model":model, "case":case_name if case_name in CASES else "manual", "preset":preset}
    prefs = values.duplicate()
    visible = true
    build_hangar(stats)

# Opened from the keyboard (Esc/H) many times a session, so it appears
# instantly: no entrance animation (v1.2 motion rules).
func build_hangar(stats: Dictionary):
    if body:
        body.hide()
        body.queue_free()
    body = Control.new()
    body.size = Vector2(1280,720)
    add_child(body)
    block(0,0,1280,720,"0a1622f2")
    label_at(66,24,800,"Hangar",32)
    label_at(67,68,1050,"Paused. Esc to resume.",14,SOFT)
    button(1074,36,158,"Resume",func(): resume_flight.emit(),true)
    # Next flight.
    card(46,112,620,470,"112639")
    label_at(70,130,560,"Next flight",17,FG)
    label_at(70,170,170,"Aircraft",16,SOFT)
    pick(240,162,402,models.map(pretty),models.find(choice.model),func(i): choice.model=models[i]; refresh_preview())
    label_at(70,226,170,"Start",16,SOFT)
    pick(240,218,402,CASE_NAMES,CASES.find(choice.case),func(i): choice.case=CASES[i]; refresh_preview())
    label_at(70,282,170,"Weather",16,SOFT)
    pick(240,274,402,presets.map(func(p): return p.name),choice.preset,func(i): choice.preset=i; refresh_preview())
    block(70,330,572,1,"ffffff14")
    preview = label_at(70,346,572,"",15,SOFT)
    preview.size.y = 120
    button(70,520,276,"Restart current",func(): fly.emit("", "", -1))
    button(366,520,276,"Fly selection",func(): fly.emit(choice.model,choice.case,choice.preset),true)
    # Sound and graphics.
    card(686,112,546,256,"112639")
    label_at(710,130,500,"Sound and graphics",17,FG)
    setting_slider(710,160,"Master volume","master")
    setting_slider(710,194,"Motor","motor")
    setting_slider(710,228,"Wind","wind")
    setting_slider(710,262,"Effects","effects")
    button(710,308,120,"Sound  "+("off" if prefs.mute else "on"),func(): prefs.mute=not prefs.mute; changed(); build_hangar(stats))
    button(836,308,126,"Stall horn  "+("on" if prefs.stall_horn else "off"),func(): prefs.stall_horn=not prefs.stall_horn; changed(); build_hangar(stats))
    button(968,308,116,"Graphics  "+prefs.quality,func(): prefs.quality="low" if prefs.quality=="high" else "high"; changed(); build_hangar(stats))
    button(1090,308,118,"Motion  "+("reduced" if prefs.get("reduce_motion",false) else "full"),func(): prefs.reduce_motion=not prefs.get("reduce_motion",false); changed(); build_hangar(stats))
    # This flight.
    card(686,384,546,198,"112639")
    label_at(710,400,300,"This flight",17,FG)
    summary = label_at(710,428,500,describe(stats),15,FG)
    summary.size.y = 104
    var report_button = button(1052,394,156,"Flight report",func(): show_report.emit())
    report_button.disabled = stats.is_empty() or stats.get("time",0.0) <= 0.0
    label_at(46,612,820,"Sound and graphics are saved immediately. Flight choices apply when you fly.",14,SOFT)
    button(904,604,158,"Launcher",func(): to_launcher.emit())
    button(1074,604,158,"Quit",func(): quit_app.emit())
    refresh_preview()

func setting_slider(x,y,title,key):
    label_at(x,y,170,title,15,SOFT)
    var bar := HSlider.new()
    bar.min_value = 0.0
    bar.max_value = 1.0
    bar.step = 0.05
    bar.value = prefs[key]
    bar.focus_mode = Control.FOCUS_NONE
    for part in ["slider","grabber_area","grabber_area_highlight"]:
        var track: StyleBoxFlat = style({"slider":"3a3f47","grabber_area":"2f6db5","grabber_area_highlight":"4a8ad6"}[part])
        track.set_corner_radius_all(3)
        track.content_margin_top = 3
        track.content_margin_bottom = 3
        track.content_margin_left = 0
        track.content_margin_right = 0
        bar.add_theme_stylebox_override(part, track)
    var readout: Label = label_at(x+430,y,70,"%d%%"%roundi(prefs[key]*100),15,TEAL)
    readout.add_theme_font_override("font",font("number"))
    bar.value_changed.connect(func(v): prefs[key]=v; readout.text="%d%%"%roundi(v*100); changed())
    put(bar,x+170,y+4,250,24)

func changed():
    settings_changed.emit(prefs.duplicate())

func _input(event):
    # Audible feedback for every mouse click on a hangar or launcher button.
    if visible and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
        ui_click.emit()

func refresh_preview():
    if preview == null: return
    var perf := {}
    var file := "res://jsbsim_root/aircraft/%s/performance.json"%choice.model
    if FileAccess.file_exists(file):
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(file))
        if parsed is Dictionary: perf = parsed
    var lines := [pretty(choice.model)+",  "+CASE_NAMES[CASES.find(choice.case)]+",  "+presets[choice.preset].name]
    if perf.has("stall_mps"):
        lines.append("Estimated stall  %.1f m/s     Cruise  %.1f m/s"%[perf.stall_mps,perf.get("cruise_mps",0.0)])
        lines.append("Static margin  %.1f%% MAC     Best L/D  %.1f"%[perf.get("static_margin_pct",0.0),perf.get("best_ld",0.0)])
    lines.append("Preliminary estimates from the builder, not measurements.")
    preview.text = "\n".join(lines)

static func describe(s: Dictionary) -> String:
    if s.is_empty() or s.get("time",0.0)<=0.0: return "No flight time yet."
    var t: Dictionary = s.get("touchdown") if s.get("touchdown") is Dictionary else {}
    var events = {"":"", "hard_landing":"Hard landing", "left_field":"Left the field", "ground_impact":"Ground impact", "obstacle":"Hit an obstacle"}
    var lines := [
        "Time  %.1f s     Airborne  %.1f s"%[s.time,s.airborne],
        "Distance  %.0f m     Peak  %.1f m/s  ·  %.1f m"%[s.distance,s.peak_speed,s.peak_height],
        "Landings  %d   (runway %d)"%[s.landings,s.runway_landings],
    ]
    if not t.is_empty():
        lines.append("Last touchdown  %.2f m/s sink  ·  %s"%[t.sink,"runway" if t.runway else "grass"])
    if s.get("event","")!="": lines.append("Ended by  "+events.get(s.event,s.event))
    return "\n".join(lines)
