extends SceneTree
# v1.1: launcher flow, camera modes and sound-effect triggers, headless.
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
    app.prefs.path = "user://test-launch-"+str(OS.get_process_id())+".cfg"
    root.add_child(app)
    app.set_process(false)
    app.set_physics_process(false)
    var l = app.launcher
    check(not l.visible, "no launcher in script mode")
    app.open_launcher()
    check(l.visible and not app.hud.visible and app.paused and app.special=="showcase", "launcher opens paused over showcase")
    check("aeroscout_s2" in l.models and "rascal" in l.models, "aircraft listed")
    # Keys do not fly the aircraft while the launcher is up.
    var w := InputEventKey.new()
    w.keycode = KEY_W
    w.pressed = true
    app._input(w)
    check(not app.held.get(KEY_W,false) and app.axes.w==0.0, "keys swallowed by launcher")
    # Preview switches the parked aircraft.
    l.choice.model = "rascal"
    l.refresh_card()
    check(app.model_id=="rascal" and app.paused, "preview loads aircraft and stays paused")
    check(l.card_title.text=="Rascal 110" and "Stall" in l.card_text.text, "aircraft card")
    # Fly with onboard view, cruise, light headwind.
    l.choice.case = "cruise"
    l.choice.preset = 1
    l.choice.view = "onboard"
    l.choice.station = 2
    var epoch = app.epoch
    l.go()
    check(not l.visible and app.hud.visible, "launcher closes")
    check(app.model_id=="rascal" and app.mode=="cruise" and app.epoch>epoch, "flight starts with the selection")
    check(app.preset==1 and app.weather.wind==2 and app.station==2 and app.special=="onboard", "weather, station and view applied")
    var saved = preload("res://scripts/settings.gd").new()
    saved.path = app.prefs.path
    saved.load_settings()
    check(saved.values.aircraft=="rascal" and saved.values.view=="onboard" and saved.values.case=="cruise", "choices persist")
    DirAccess.remove_absolute(saved.path)
    # Camera modes against a synthetic state.
    var s = {"model":"rascal","span":2.79,"pos":[0,30,-50],"phi":0.3,"theta":0.1,"psi":0.5,"cg":[0.6,0,0.1],
        "ail":0.0,"right":0.0,"ele":0.0,"rud":0.0,"rpm":5000.0,"phase":0.0,"t":5.0,"paused":false,"done":false,"speed":14.0}
    app.latest = s
    app.aircraft.apply(s)
    for view in ["onboard","orbit","","chase"]:
        app.special = view if view!="chase" else ""
        app.chase = view=="chase"
        app.snap_view = true
        app.aim(0.016)
        var d = app.camera.position.distance_to(app.aircraft.position)
        check(app.camera.basis.is_finite() and app.camera.position.is_finite(), "camera finite "+view)
        if view=="onboard": check(d<0.5*2.79 and app.camera.near<0.05, "onboard eye on the aircraft")
        if view=="orbit": check(d>1.5*2.79, "orbit stands off")
    app.special = ""
    app.command(KEY_B)
    check(app.special=="onboard" and not app.chase, "B onboard")
    app.command(KEY_B)
    check(app.special=="", "B toggles back")
    app.command(KEY_O)
    check(app.special=="orbit", "O orbit")
    var yaw = app.orbit_yaw
    var drag := InputEventMouseMotion.new()
    drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
    drag.relative = Vector2(40,10)
    app._input(drag)
    check(app.orbit_yaw!=yaw, "right drag orbits")
    app.command(KEY_C)
    check(app.special=="" and app.chase, "C returns to chase")
    app.command(KEY_V)
    check(not app.chase and app.special=="", "V returns to pilot station")
    # Sound effects fire on events only, never on reset.
    var a = app.audio
    var st = {"epoch":7,"t":0.1,"wow":false,"collision":"","stats":{}}
    a.follow(st,true,0.016)
    st.t = 2.0
    a.follow(st,true,0.016)
    check(a.events.is_empty(), "no event while airborne")
    st.wow = true
    st.stats = {"touchdown":{"sink":1.2}}
    a.follow(st,true,0.016)
    check(a.events==["thump"] and a.thump_amp>0.6, "touchdown thump scales with sink")
    st.collision = "Hangar"
    a.follow(st,true,0.016)
    check(a.events==["thump","crash"], "crash on collision")
    a.events.clear()
    a.follow({"epoch":8,"t":0.0,"wow":true,"collision":"Hangar"},true,0.016)
    check(a.events.is_empty(), "reset re-arms silently")
    a.follow({"epoch":8,"t":3.0,"wow":false,"alpha":16.0,"stall":14.0,"speed":9.0},true,0.016)
    check(a.stalling, "stall horn arms near stall")
    a.follow({"epoch":8,"t":3.1,"wow":false,"alpha":4.0,"stall":14.0,"speed":15.0},true,0.016)
    check(not a.stalling, "stall horn off at normal alpha")
    a.onboard = false
    a.distance = 80.0
    check(a.falloff()<0.15, "distant aircraft is quieter")
    # Smoke ribbon: continuous points while airborne, cleared on reset.
    var fx = app.effects
    app.command(KEY_T)
    check(fx.smoke_on, "T toggles smoke")
    for i in range(60): fx.follow(Vector3(i*0.33,20,0),true,1.1,1.0/30.0,Vector3(0,2,30))
    check(fx.points.size()>=70, "smoke ribbon is continuous "+str(fx.points.size()))
    fx.follow(Vector3(30,0.1,0),false,1.1,1.0/30.0,Vector3.ZERO)
    var kept = fx.points.size()
    fx.follow(Vector3(31,0.1,0),false,1.1,1.0/30.0,Vector3.ZERO)
    check(fx.points.size()==kept, "no new smoke on the ground")
    app.reset("manual")
    check(fx.points.is_empty(), "reset clears smoke")
    # Hangar back to the launcher.
    app.command(KEY_ESCAPE)
    app.hangar.to_launcher.emit()
    check(app.launcher.visible and not app.hangar.visible and not app.hud.visible, "hangar returns to launcher")
    print("PASS / launcher" if errors==0 else "FAIL / launcher")
    quit(errors)
