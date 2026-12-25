extends "res://scripts/hangar.gd"
# v1.1 start screen. Shown on a normal launch, over a slow orbit of the parked
# aircraft. Choose aircraft, start, weather, view, controls, display and
# sound, then Fly. Automated runs (smoke, demos, mouse test) never show it.
signal launch(choice: Dictionary)
signal open_controls
signal pick_device(id: String)
signal preview_model(model: String)

const VIEW_NAMES = ["Pilot on the ground","Chase","Onboard (FPV)","Free orbit"]
const STATIONS = ["Runway threshold","Midfield","Far end","Close inspection"]
var card: Label
var card_title: Label

static func logo() -> Texture2D:
    # Loaded from bytes: the project ships without an import cache.
    var img := Image.new()
    if img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://icon.png"))!=OK: return null
    return ImageTexture.create_from_image(img)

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
    build_launcher()

func build_launcher():
    if body:
        body.hide()
        body.queue_free()
    body = Control.new()
    body.size = Vector2(1280,720)
    add_child(body)
    # Left panel over the live 3D view.
    block(0,0,640,720,"0b1826ee")
    block(640,0,2,720,"57e4ca55")
    var icon := TextureRect.new()
    icon.texture = logo()
    icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    put(icon,40,30,84,84)
    label_at(142,34,480,"RC Flight Simulator",34)
    label_at(144,82,480,"DESIGN IT  •  BUILD IT  •  LEARN TO FLY IT     v"+str(ProjectSettings.get_setting("application/config/version","1.1")),13,TEAL)
    label_at(40,136,560,"AIRCRAFT",13,TEAL)
    pick(40,158,560,models.map(pretty),models.find(choice.model),func(i): choice.model=models[i]; refresh_card())
    label_at(40,212,270,"START",13,TEAL)
    pick(40,234,270,CASE_NAMES,CASES.find(choice.case),func(i): choice.case=CASES[i]; refresh_card())
    label_at(330,212,270,"WEATHER",13,TEAL)
    pick(330,234,270,presets.map(func(p): return p.name),choice.preset,func(i): choice.preset=i; refresh_card())
    label_at(40,288,270,"CAMERA",13,TEAL)
    pick(40,310,270,VIEW_NAMES,["pilot","chase","onboard","orbit"].find(choice.view),func(i): choice.view=["pilot","chase","onboard","orbit"][i])
    label_at(330,288,270,"PILOT STATION",13,TEAL)
    pick(330,310,270,STATIONS,choice.station,func(i): choice.station=i)
    label_at(40,364,560,"CONTROLS",13,TEAL)
    var ids := ["keys","mouse"]
    var names := ["Keyboard","Mouse stick"]
    for id in radio.devices:
        if id in ids: continue
        ids.append(id)
        names.append(str(radio.devices[id].get("name",id)).left(34))
    if not radio.devices.keys().any(func(d): return str(d).begins_with("pad")):
        ids.append("pad")
        names.append("Gamepad (plug in first)")
    var current: int = maxi(0, ids.find(radio.active))
    pick(40,386,370,names,current,func(i): pick_device.emit(ids[i]))
    button(420,386,180,"Set up   F1",func(): open_controls.emit())
    label_at(40,440,560,"DISPLAY AND SOUND",13,TEAL)
    button(40,462,180,"Fullscreen  "+("ON" if prefs.fullscreen else "OFF"),func(): prefs.fullscreen=not prefs.fullscreen; changed(); build_launcher())
    button(230,462,180,"Graphics  "+prefs.quality.to_upper(),func(): prefs.quality="low" if prefs.quality=="high" else "high"; changed(); build_launcher())
    button(420,462,180,"Stall horn  "+("ON" if prefs.stall_horn else "OFF"),func(): prefs.stall_horn=not prefs.stall_horn; changed(); build_launcher())
    setting_slider(40,514,"Volume","master")
    setting_slider(40,550,"Effects","effects")
    var fly_button = button(40,612,370,"FLY",func(): go(),true)
    fly_button.add_theme_font_size_override("font_size",22)
    fly_button.size.y = 56
    button(420,612,180,"Quit",func(): quit_app.emit())
    fly_button.size.y = 56
    label_at(40,680,600,"Enter  Fly      F11  Fullscreen      In flight:  Esc  Hangar     C B O V  Cameras",13,SOFT)
    # Aircraft card on the right.
    block(860,500,380,190,"0b1826dd")
    block(860,500,4,190,"57e4ca")
    card_title = label_at(880,512,350,"",22)
    card = label_at(880,550,350,"",14,FG)
    card.size.y = 130
    refresh_card()

func refresh_card():
    if card == null: return
    var perf := {}
    var file := "res://jsbsim_root/aircraft/%s/performance.json"%choice.model
    if FileAccess.file_exists(file):
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(file))
        if parsed is Dictionary: perf = parsed
    card_title.text = pretty(choice.model)
    var lines := [CASE_NAMES[CASES.find(choice.case)]+"   •   "+presets[choice.preset].name]
    if perf.has("stall_mps"):
        lines.append("Stall  %.1f m/s      Cruise  %.1f m/s"%[perf.stall_mps,perf.get("cruise_mps",0.0)])
        lines.append("Static margin  %.1f%% MAC"%perf.get("static_margin_pct",0.0))
        lines.append("Best L/D  %.1f  at  %.1f m/s"%[perf.get("best_ld",0.0),perf.get("glide_mps",0.0)])
    lines.append("Builder estimates, not measurements.")
    card.text = "\n".join(lines)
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
