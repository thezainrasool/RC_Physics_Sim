extends "res://scripts/hangar.gd"
# v1.1 start screen. Shown on a normal launch, over a slow orbit of the parked
# aircraft. Choose aircraft, start, weather, view, controls, display and
# sound, then Fly. Automated runs (smoke, demos, mouse test) never show it.
signal launch(choice: Dictionary)
signal open_controls
signal pick_device(id: String)
signal preview_model(model: String)
signal open_designer(model: String)

const VIEW_NAMES = ["Pilot on the ground","Chase","Onboard (FPV)","Free orbit"]
const STATIONS = ["Runway threshold","Midfield","Far end","Close inspection"]
var card_text: Label
var card_title: Label

# Brand artwork, loaded from bytes: the project ships without an import cache.
func picture(name: String, x, y, w, h):
    var img := Image.new()
    if img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://brand/%s.png" % name)) != OK: return
    img.generate_mipmaps()
    var rect := TextureRect.new()
    rect.texture = ImageTexture.create_from_image(img)
    rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    put(rect, x, y, w, h)

func open_launcher(model: String, values: Dictionary, controller):
    radio = controller
    models = installed()
    if model not in models and model!="": models.append(model)
    if models.is_empty(): models = [model]
    prefs = values.duplicate()
    choice = {"model": model if model in models else models[0],
        "case": prefs.case, "preset": prefs.preset, "view": prefs.view, "station": prefs.station}
    visible = true
    layer = 9   # the controls panel (layer 10) opens on top
    build_launcher(true)

const ENDURANCE = [0.0, 0.1, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0]

static func endurance_name(h: float) -> String:
    if h <= 0.0: return "Unlimited"
    return "%.2f h    %d min" % [h, roundi(h*60.0)]

# Left column: everything you set up. Right: a card for the chosen aircraft
# over the live 3D view. animate=true only when the launcher first opens
# (rare, so it may move); toggles rebuild it instantly.
func build_launcher(animate := false):
    if body:
        body.hide()
        body.queue_free()
    body = Control.new()
    body.size = Vector2(1280,720)
    add_child(body)
    var root := body
    # Aircraft card (support): built first so the panel draws over the scene.
    var right := Control.new()
    right.size = Vector2(1280,720)
    right.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(right)
    body = right
    card(848,486,408,210,"101113")
    card_title = label_at(870,500,370,"",24)
    card_text = label_at(870,540,370,"",14,FG)
    card_text.size.y = 150
    # Setup panel (lead).
    var left := Control.new()
    left.size = Vector2(1280,720)
    left.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(left)
    body = left
    card(24,24,592,672,"101113")
    picture("symbol",48,42,84,76)
    picture("wordmark",148,54,308,42)
    var version = label_at(476,76,116,"Version "+str(ProjectSettings.get_setting("application/config/version","")),13,SOFT)
    version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    label_at(48,140,544,"Aircraft",14,SOFT)
    button(456,162,136,"Design new",func(): open_designer.emit(choice.model))
    pick(48,162,400,models.map(pretty),models.find(choice.model),func(i): choice.model=models[i]; refresh_card())
    label_at(48,214,266,"Start",14,SOFT)
    pick(48,236,266,CASE_NAMES,CASES.find(choice.case),func(i): choice.case=CASES[i]; refresh_card())
    label_at(326,214,266,"Weather",14,SOFT)
    pick(326,236,266,presets.map(func(p): return p.name),choice.preset,func(i): choice.preset=i; refresh_card())
    label_at(48,288,266,"Camera",14,SOFT)
    pick(48,310,266,VIEW_NAMES,["pilot","chase","onboard","orbit"].find(choice.view),func(i): choice.view=["pilot","chase","onboard","orbit"][i])
    label_at(326,288,266,"Pilot station",14,SOFT)
    pick(326,310,266,STATIONS,choice.station,func(i): choice.station=i)
    label_at(48,362,266,"Battery endurance",14,SOFT)
    var e_index := ENDURANCE.find(prefs.get("endurance",0.25))
    if e_index < 0: e_index = 2
    pick(48,384,266,ENDURANCE.map(func(h): return endurance_name(h)),e_index,func(i): prefs.endurance=ENDURANCE[i]; changed(); refresh_card())
    label_at(326,362,266,"Controls",14,SOFT)
    var ids := ["keys","mouse"]
    var names := ["Keyboard","Mouse stick"]
    for id in radio.devices:
        if id in ids: continue
        ids.append(id)
        names.append(str(radio.devices[id].get("name",id)).left(26))
    if not radio.devices.keys().any(func(d): return str(d).begins_with("pad")):
        ids.append("pad")
        names.append("Gamepad (plug in)")
    var current: int = maxi(0, ids.find(radio.active))
    pick(326,384,186,names,current,func(i): pick_device.emit(ids[i]))
    button(520,384,72,"F1",func(): open_controls.emit())
    label_at(48,436,544,"Display and sound",14,SOFT)
    button(48,458,176,"Fullscreen  "+("on" if prefs.fullscreen else "off"),func(): prefs.fullscreen=not prefs.fullscreen; changed(); build_launcher())
    button(232,458,176,"Graphics  "+prefs.quality,func(): prefs.quality="low" if prefs.quality=="high" else "high"; changed(); build_launcher())
    button(416,458,176,"Stall horn  "+("on" if prefs.stall_horn else "off"),func(): prefs.stall_horn=not prefs.stall_horn; changed(); build_launcher())
    setting_slider(48,512,"Volume","master")
    setting_slider(48,546,"Effects","effects")
    var fly_button = button(48,598,360,"Fly",func(): go(),true)
    fly_button.add_theme_font_size_override("font_size",22)
    fly_button.size.y = 56
    var quit_button = button(420,598,172,"Quit",func(): quit_app.emit())
    quit_button.size.y = 56
    label_at(48,664,560,"Enter to fly.  F11 for full screen.  In flight, Esc opens the hangar.",13,Color("8b9097"))
    body = root
    refresh_card()
    if animate:
        enter(left, 12.0, 0.0, 0.26)
        enter(right, 8.0, 0.08, 0.22)

func refresh_card():
    if card_text == null: return
    var perf := {}
    var file := "res://jsbsim_root/aircraft/%s/performance.json"%choice.model
    if FileAccess.file_exists(file):
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(file))
        if parsed is Dictionary: perf = parsed
    card_title.text = pretty(choice.model)
    var lines := [CASE_NAMES[CASES.find(choice.case)]+",  "+presets[choice.preset].name]
    if perf.has("stall_mps"):
        lines.append("Stall  %.1f m/s      Cruise  %.1f m/s"%[perf.stall_mps,perf.get("cruise_mps",0.0)])
        lines.append("Static margin  %.1f%% MAC"%perf.get("static_margin_pct",0.0))
        lines.append("Best L/D  %.1f  at  %.1f m/s"%[perf.get("best_ld",0.0),perf.get("glide_mps",0.0)])
    lines.append("Battery  "+endurance_name(prefs.get("endurance",0.25)).replace("    ",", ")+(" at cruise" if prefs.get("endurance",0.25) > 0 else ""))
    lines.append("Builder estimates, not measurements.")
    card_text.text = "\n".join(lines)
    preview_model.emit(choice.model)

func go():
    prefs.aircraft = choice.model
    prefs.case = choice.case
    prefs.preset = choice.preset
    prefs.view = choice.view
    prefs.station = choice.station
    changed()
    launch.emit(choice.duplicate())

func _unhandled_key_input(event):
    if visible and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
        go()
