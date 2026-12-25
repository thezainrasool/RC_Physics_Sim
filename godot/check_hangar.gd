extends SceneTree
# v0.8a: hangar, settings persistence, audio levels and HUD cues, headless.
var app
var errors := 0
func check(ok,txt):
    if not ok:
        errors+=1
        printerr("FAIL / ",txt)
func _initialize():
    call_deferred("start")
func start():
    app = load("res://scenes/Main.tscn").instantiate()
    app.prefs.path = "user://test-settings-"+str(OS.get_process_id())+".cfg"
    root.add_child(app)
    app.set_process(false)
    app.set_physics_process(false)
    app.prefs.path = "user://test-settings-"+str(OS.get_process_id())+".cfg"
    var h = app.hangar
    # Opening pauses and freezes throttle.
    app.axes.w = 0.4
    app.command(KEY_ESCAPE)
    check(h.visible and app.paused, "Esc opens hangar and pauses")
    check(is_equal_approx(app.axes.w,0.4), "opening the hangar does not change throttle")
    var keys := InputEventKey.new()
    keys.keycode = KEY_W
    keys.pressed = true
    app._input(keys)
    check(is_equal_approx(app.axes.w,0.4) and not app.held.get(KEY_W,false), "keys are swallowed while the hangar is open")
    check("aeroscout_s2" in h.models and "rascal" in h.models, "installed aircraft are listed")
    # Settings save immediately and reload.
    h.prefs.master = 0.35
    h.prefs.quality = "low"
    h.changed()
    check(app.prefs.values.master==0.35 and app.get_viewport().msaa_3d==Viewport.MSAA_DISABLED, "settings apply")
    var again = preload("res://scripts/settings.gd").new()
    again.path = app.prefs.path
    check(again.load_settings().master==0.35 and again.values.quality=="low", "settings persist")
    # Bad values in the file are clamped or replaced.
    var cfg := ConfigFile.new()
    cfg.set_value("settings","master",7.0)
    cfg.set_value("settings","quality","ultra")
    cfg.save(again.path)
    check(again.load_settings().master==1.0 and again.values.quality=="high", "settings are validated")
    DirAccess.remove_absolute(again.path)
    # Flying a selection switches aircraft, case and weather.
    var epoch = app.epoch
    h.fly.emit("rascal","takeoff",2)
    check(not h.visible and app.model_id=="rascal" and app.mode=="takeoff" and app.epoch>epoch, "fly selection")
    check(app.weather.direction==90 and app.preset==2, "weather preset applied")
    app.command(KEY_ESCAPE)
    h.fly.emit("","",-1)
    check(app.model_id=="rascal" and app.mode=="takeoff", "restart keeps the selection")
    app.command(KEY_H)
    var esc := InputEventKey.new()
    esc.keycode = KEY_ESCAPE
    esc.pressed = true
    app._input(esc)
    check(not h.visible and app.paused, "Esc resumes to a paused flight")
    # Audio follows RPM, load and airspeed, and mute silences it.
    var a = app.audio
    a.configure({"master":1.0,"motor":1.0,"wind":1.0,"mute":false})
    for i in range(200): a.follow({"rpm":9000.0,"thr":0.8,"speed":20.0},true,0.05)
    var loud = a.level()
    for i in range(200): a.follow({"rpm":3000.0,"thr":0.2,"speed":5.0},true,0.05)
    var soft = a.level()
    check(loud.x>soft.x*2 and loud.y>soft.y*4, "audio scales with rpm and airspeed")
    a.mute = true
    check(a.level()==Vector2.ZERO, "mute")
    for i in range(200): a.follow({"rpm":9000.0},false,0.05)
    a.mute = false
    check(a.level().x<0.01, "silent when paused")
    # HUD cues.
    var s={"model":"aeroscout_s2","wow":false,"t":3.0,"speed":7.5,"case":"manual","error":"","done":false,"paused":false,"alpha":5.0,"stall":14.0,"stall_mps":6.84,"alt_m":10.0,"thr":0.5,"rpm":5000.0,"pos":[0,0,0]}
    app.hud.refresh(s,false,false)
    check(app.hud.alert.text.begins_with("LOW AIRSPEED"), "low speed cue")
    s.speed = 12.0
    app.hud.refresh(s,false,false)
    check(app.hud.alert.text=="", "no cue at normal speed")
    app.hud.refresh(s,false,true)
    check(app.hud.alert.text.begins_with("FLIGHT LINK LOST"), "link loss indicator")
    var text = h.describe({"time":30.0,"airborne":20.0,"distance":410.0,"peak_speed":18.0,"peak_height":40.0,"landings":1,"runway_landings":1,"touchdown":{"sink":0.4,"runway":true},"event":""})
    check("runway 1" in text and "0.40 m/s sink" in text, "flight summary text")
    print("PASS / hangar" if errors==0 else "FAIL / hangar")
    quit(errors)
