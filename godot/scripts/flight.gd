extends Node3D

const Airframe = preload("res://scripts/airframe.gd")
const DEMOS = ["takeoff","cruise","landing","loop","barrel_roll"]
var aircraft := Airframe.new()
var hud := preload("res://scripts/hud.gd").new()
var camera := Camera3D.new()
var peer := PacketPeerUDP.new()
var model_id := "aeroscout_s2"
var mode := "manual"
var epoch := 0
var seq := 0
var last_ms := -10000
var latest := {}
var chase := false
var paused := false
var axes := Vector4.ZERO
var smoke
var radio := preload("res://scripts/controls.gd").new()
var setup := preload("res://scripts/setup.gd").new()
var notice := ""
var raw := {}
var held := {}
var field := preload("res://scripts/field.gd").new()
var conditions := preload("res://scripts/conditions.gd").new()
var weather := {}
var station := 0
var zoom := 1.0
var snap_view := true
var samples := []
var render_clock := -1.0
var behind := Vector3.BACK
var hangar := preload("res://scripts/hangar.gd").new()
var prefs := preload("res://scripts/settings.gd").new()
var audio := preload("res://scripts/audio.gd").new()
var preset := 0
var launcher := preload("res://scripts/launcher.gd").new()
var special := ""        # "", "onboard", "orbit" or "showcase" (launcher backdrop)
var orbit_yaw := 0.7
var orbit_pitch := 0.28
var orbit_distance := 1.0
var automated := false
var explicit_preset := false
var lockstep := false    # recording with --write-movie: host steps per command
var effects := preload("res://scripts/effects.gd").new()
var debrief := preload("res://scripts/debrief.gd").new()
var designer := preload("res://scripts/designer.gd").new()
var flight_log := preload("res://scripts/flight_log.gd").new()
var debriefed := -1        # epoch whose report was already shown
var ended_at := -1.0       # wall time the current flight ended
var stopped_at := -1.0     # sim time the aircraft came to rest after landing

# The app was called "RC Flight Simulator" before v1.4: carry over settings
# and stick calibration once.
func adopt_old_settings():
    var old := OS.get_user_data_dir().get_base_dir().path_join("RC Flight Simulator")
    for file in ["settings.cfg", "controls-v1.cfg"]:
        if FileAccess.file_exists(old.path_join(file)) and not FileAccess.file_exists("user://" + file):
            DirAccess.copy_absolute(old.path_join(file), ProjectSettings.globalize_path("user://" + file))

func _ready():
    preload("res://scripts/setup.gd").use_menu_font()
    adopt_old_settings()
    var explicit_aircraft := false
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--aircraft="):
            model_id = arg.get_slice("=",1)
            explicit_aircraft = true
        if arg=="--no-launcher": automated = true
        if arg=="--lockstep": lockstep = true
        if arg.begins_with("--case="): mode = arg.get_slice("=",1)
        if arg=="--verify-demos":
            smoke = preload("res://scripts/verify_demos.gd").new()
        if arg=="--mouse-test":
            smoke = preload("res://scripts/mouse_test.gd").new()
        if arg=="--smoke":
            smoke = preload("res://scripts/smoke.gd").new()
    # Check scripts run the scene with --script; they never want the launcher.
    if "--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args(): automated = true
    if smoke:
        mode = "manual"
        automated = true
        radio.path="user://smoke-"+str(OS.get_process_id())+".cfg"
        prefs.path="user://smoke-settings-"+str(OS.get_process_id())+".cfg"
    if DisplayServer.get_name()=="headless": automated = true
    prefs.load_settings()
    if not explicit_aircraft and not automated and prefs.values.aircraft in launcher.installed():
        model_id = prefs.values.aircraft
    if peer.bind(5005,"127.0.0.1")!=OK or peer.set_dest_address("127.0.0.1",5006)!=OK:
        push_error("Cannot open the local flight link. Close other simulator instances.")
        get_tree().quit(2)
        return
    add_child(field)
    weather=conditions.presets[0].values.duplicate()
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--preset="):
            preset=clampi(int(arg.get_slice("=",1)),0,conditions.presets.size()-1)
            explicit_preset=true
            weather=conditions.presets[preset].values.duplicate()
    add_child(effects)
    add_child(aircraft)
    if not aircraft.load_aircraft(model_id):
        push_error("Invalid aircraft mesh or hinges for "+model_id)
        get_tree().quit(2)
        return
    camera.near = 0.12
    camera.far = 2100
    add_child(camera)
    add_child(hud)
    add_child(setup)
    add_child(conditions)
    add_child(hangar)
    add_child(launcher)
    add_child(debrief)
    add_child(designer)
    launcher.open_designer.connect(func(m): launcher.visible = false; designer.open_designer(m))
    designer.closed.connect(func(): launcher.open_launcher(model_id,prefs.values,radio))
    designer.fly_design.connect(fly_new_design)
    designer.ui_click.connect(func(): audio.click())
    debrief.fly_again.connect(func(): close_debrief(); reset(mode))
    debrief.to_hangar.connect(func(): close_debrief(); open_hangar())
    debrief.ui_click.connect(func(): audio.click())
    hangar.show_report.connect(func(): hangar.visible = false; open_debrief())
    launcher.launch.connect(start_flight)
    launcher.open_controls.connect(show_panel)
    launcher.pick_device.connect(launcher_device)
    launcher.preview_model.connect(launcher_preview)
    launcher.settings_changed.connect(apply_settings)
    launcher.quit_app.connect(func(): get_tree().quit())
    launcher.ui_click.connect(func(): audio.click())
    hangar.ui_click.connect(func(): audio.click())
    hangar.to_launcher.connect(open_launcher)
    conditions.apply_conditions.connect(change_conditions)
    setup.close_setup.connect(close_panel)
    hangar.resume_flight.connect(close_hangar)
    hangar.fly.connect(fly_selection)
    hangar.settings_changed.connect(apply_settings)
    hangar.quit_app.connect(func(): get_tree().quit())
    add_child(audio)
    apply_settings(prefs.values,false)
    radio.select("keys",radio.load_profile("keys"))
    Input.joy_connection_changed.connect(joy_connection)
    if not explicit_preset and not automated:
        preset = prefs.values.preset
        weather = conditions.presets[preset].values.duplicate()
    reset(mode)
    if not automated:
        open_launcher()

func launcher_device(id: String):
    switch_to(id)
    if launcher.visible and not setup.visible:
        launcher.build_launcher()

func launcher_preview(m: String):
    if m!=model_id:
        load_model(m,"manual")
    pause_input()

func fly_new_design(name: String):
    designer.visible = false
    launcher.open_launcher(model_id,prefs.values,radio)
    launcher.choice.model = name
    launcher.go()

func open_debrief():
    if flight_log.rows.is_empty(): return
    pause_input()
    hud.visible = false
    var perf := {}
    var file := "res://jsbsim_root/aircraft/%s/performance.json"%model_id
    if FileAccess.file_exists(file):
        var parsed = JSON.parse_string(FileAccess.get_file_as_string(file))
        if parsed is Dictionary: perf = parsed
    var st: Dictionary = flight_log.summary()
    var ended: String = {"":"in flight","hard_landing":"hard landing","left_field":"left the field","ground_impact":"ground impact","obstacle":"hit an obstacle"}.get(st.event,"")
    if st.event=="" and flight_log.final.get("done",false): ended = "demo complete"
    elif st.event=="" and st.touchdown is Dictionary and flight_log.final.get("wow",false): ended = "landed"
    var line := "%s,  %s,  %s,  ended: %s" % [hangar.pretty(model_id), hangar.CASE_NAMES[hangar.CASES.find(mode)] if mode in hangar.CASES else mode, conditions.presets[preset].name, ended]
    debriefed = latest.get("epoch",-1)
    debrief.open_debrief(flight_log, perf, line)

func close_debrief():
    debrief.visible = false
    hud.visible = true
    held.clear()
    radio.clear()

# A flight ends on a crash, at the end of a demo, or when a manual flight has
# landed and stopped. The report then opens by itself (not in automated runs).
func watch_for_end():
    if automated or latest.is_empty() or launcher.visible or hangar.visible or setup.visible or conditions.visible or debrief.visible: return
    if latest.get("epoch",-1)==debriefed: return
    var stats: Dictionary = latest.get("stats",{})
    var now := Time.get_ticks_msec()/1000.0
    var ended: bool = latest.get("done",false)
    if not ended and mode=="manual" and latest.get("wow",false) and stats.get("airborne",0.0)>3.0 and stats.get("touchdown") is Dictionary:
        if latest.get("ground_speed",9.0)<0.3:
            if stopped_at<0: stopped_at = latest.t
            ended = latest.t-stopped_at>1.5
        else:
            stopped_at = -1.0
    if not ended:
        ended_at = -1.0
        return
    if ended_at<0: ended_at = now
    if now-ended_at>1.2: open_debrief()

func open_launcher():
    hangar.visible = false
    hud.visible = false
    special = "showcase"
    snap_view = true
    launcher.open_launcher(model_id,prefs.values,radio)
    pause_input()

func start_flight(choice: Dictionary):
    launcher.visible = false
    hud.visible = true
    preset = choice.preset
    weather = conditions.presets[preset].values.duplicate()
    station = choice.station
    chase = choice.view=="chase"
    special = choice.view if choice.view in ["onboard","orbit"] else ""
    snap_view = true
    prefs.apply_window(prefs.values.fullscreen)
    if not load_model(choice.model,choice.case):
        notice = "Could not load "+choice.model

func set_view(name: String):
    special = name if special!=name else ""
    if special!="": chase = false
    snap_view = true

func joy_connection(id,connected):
    if not connected and radio.active=="pad"+str(id):
        radio.disconnected = true
        pause_input()

func reset(new_mode: String):
    radio.clear()
    held.clear()
    epoch += 1
    mode = new_mode
    paused = false
    latest = {}
    samples.clear()
    render_clock=-1
    snap_view=true
    axes = Vector4.ZERO
    behind = Vector3.BACK
    aircraft.visible = false
    effects.clear()

func cycle_aircraft():
    if latest.is_empty() or latest.models.size()<2: return
    var models: Array = latest.models
    load_model(models[(models.find(model_id)+1)%models.size()],"manual")

func load_model(next: String, new_mode: String) -> bool:
    if next==model_id:
        reset(new_mode)
        return true
    var replacement := Airframe.new()
    add_child(replacement)
    if not replacement.load_aircraft(next):
        replacement.queue_free()
        push_error("Could not load "+next)
        return false
    aircraft.visible = false
    aircraft.queue_free()
    aircraft = replacement
    model_id = next
    reset(new_mode)
    return true

func apply_settings(values: Dictionary, persist:=true):
    prefs.values = values.duplicate()
    preload("res://scripts/setup.gd").reduce_motion = prefs.values.get("reduce_motion",false)
    audio.configure(prefs.values)
    prefs.apply_quality(get_viewport(),prefs.values.quality)
    if persist: prefs.save_settings()

func open_hangar():
    pause_input()
    hud.visible = true
    hangar.open_hangar(model_id,mode,preset,prefs.values,latest.get("stats",{}))

func close_hangar():
    hangar.visible = false
    held.clear()
    radio.clear()
    # Stay paused; P resumes, as after the other panels.

func fly_selection(next: String, new_mode: String, new_preset: int):
    hangar.visible = false
    held.clear()
    if next=="":
        reset(mode)
        return
    preset = new_preset
    weather = conditions.presets[preset].values.duplicate()
    if not load_model(next,new_mode):
        notice = "Could not load "+next

func _notification(what):
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT and not smoke:
        pause_input()

func pause_input():
    paused = true
    held.clear()
    radio.clear()
    if radio.active not in radio.LOCAL: axes.w=0.0

func show_panel():
    pause_input()
    setup.open_panel(radio)

func close_panel(applied):
    setup.visible = false
    held.clear()
    if applied:
        axes = Vector4.ZERO
        notice = ""
    pause_input()

func switch_to(id):
    if id=="pad":
        id = ""
        for choice in radio.devices:
            if choice.begins_with("pad"):
                id=choice
                break
        if id=="":
            show_panel()
            setup.message("No gamepad detected. Check the device list for a USB joystick.",true)
            return
    if not radio.select(id,radio.load_profile(id)):
        show_panel()
        return
    axes = Vector4.ZERO
    held.clear()
    notice = ""
    if mode!="manual" or id not in radio.LOCAL: pause_input()

func change_conditions(options,pilot,magnification):
    weather=options
    station=pilot
    zoom=magnification
    reset(mode)

func edit_conditions():
    pause_input()
    conditions.edit(weather,station,zoom)

func _input(event):
    if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F11:
        prefs.values.fullscreen = DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_FULLSCREEN
        prefs.apply_window(prefs.values.fullscreen)
        prefs.save_settings()
        if launcher.visible: launcher.build_launcher()
        get_viewport().set_input_as_handled()
        return
    if launcher.visible:
        if setup.visible:
            if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_F1]:
                close_panel(false)
                launcher.open_launcher(model_id,prefs.values,radio)
                get_viewport().set_input_as_handled()
            else:
                setup.preview_input(event)
            return
        if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F1:
            show_panel()
        return
    if special=="orbit" and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
        orbit_yaw -= event.relative.x*0.006
        orbit_pitch = clampf(orbit_pitch+event.relative.y*0.005,-0.2,1.45)
        return
    if special=="orbit" and radio.active!="mouse" and event is InputEventMouseButton and event.pressed:
        if event.button_index==MOUSE_BUTTON_WHEEL_UP: orbit_distance=maxf(0.35,orbit_distance*0.9)
        if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: orbit_distance=minf(6.0,orbit_distance*1.1)
    if debrief.visible:
        if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
            close_debrief()
            open_hangar()
            get_viewport().set_input_as_handled()
        return
    if hangar.visible:
        if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
            close_hangar()
            get_viewport().set_input_as_handled()
        return
    if conditions.visible:
        if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_F2]:
            conditions.visible=false
            get_viewport().set_input_as_handled()
        return
    if setup.visible:
        if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_F1]:
            close_panel(false)
            get_viewport().set_input_as_handled()
        else:
            setup.preview_input(event)
        return
    var tool_key := hud.toolbar_key(event)
    if tool_key != -1:
        command(tool_key)
        get_viewport().set_input_as_handled()
        return
    if radio.active=="mouse" and not paused and mode=="manual" and event is InputEventMouse:
        axes.w=radio.mouse(event,axes.w)
    if not event is InputEventKey or event.echo: return
    var key = event.keycode
    held[key] = event.pressed
    if event.pressed: command(key)

func command(key):
    match key:
        KEY_ESCAPE, KEY_H: open_hangar()
        KEY_F1: show_panel()
        KEY_F2: edit_conditions()
        KEY_V:
            station=(station+1)%4
            chase=false
            special=""
            snap_view=true
        KEY_B: set_view("onboard")
        KEY_T: effects.toggle_smoke()
        KEY_O: set_view("orbit")
        KEY_EQUAL,KEY_PLUS,KEY_KP_ADD: zoom=minf(2.,zoom+.1)
        KEY_MINUS,KEY_KP_SUBTRACT: zoom=maxf(.6,zoom-.1)
        KEY_0: zoom=1.0
        KEY_J: switch_to("mouse")
        KEY_K: switch_to("keys")
        KEY_G: switch_to("pad")
        KEY_F: radio.high=not radio.high
        KEY_X:
            axes.w=0.0
            radio.interlock=radio.active not in radio.LOCAL
        KEY_TAB: cycle_aircraft()
        KEY_C:
            chase = not chase if special=="" else true
            special = ""
            snap_view=true
        KEY_P:
            if paused and not radio.disconnected:
                paused=false
                notice=""
            else: pause_input()
        KEY_R: reset(mode)
        KEY_M: reset("manual")
        KEY_SPACE:
            if not latest.is_empty() and mode!="manual" and not latest.done:
                var c = latest.commands
                axes = Vector4(c[0],c[1],c[2],c[3])
                mode = "manual"
                radio.clear()
        KEY_1,KEY_2,KEY_3,KEY_4,KEY_5: reset(DEMOS[key-KEY_1])

func _physics_process(dt):
    if radio.disconnected:
        pause_input()
        axes=Vector4.ZERO
    if mode=="manual" and not paused:
        axes = radio.fly(axes,held,dt)
    seq += 1
    var cmd = {"model":model_id,"seq":seq,"epoch":epoch,"case":mode,"paused":paused,
        "weather":weather,"endurance":prefs.values.get("endurance",0.25),"receiver":radio.active,"ail":axes.x,"ele":axes.y,"rud":axes.z,"thr":axes.w}
    peer.put_packet(JSON.stringify(cmd).to_utf8_buffer())

func _process(dt):
    while peer.get_available_packet_count():
        var packet = peer.get_packet()
        if peer.get_packet_ip()!="127.0.0.1" or peer.get_packet_port()!=5006: continue
        var s = JSON.parse_string(packet.get_string_from_utf8())
        if not s is Dictionary or s.get("epoch")!=epoch or s.get("model")!=model_id: continue
        if not latest.is_empty() and s.seq<latest.seq: continue
        last_ms = Time.get_ticks_msec()
        if samples.is_empty() or s.t>samples.back().t:
            samples.append(s)
            if samples.size()>10: samples.pop_front()
        latest = s
        raw = s.get("devices",{})
    var lost = Time.get_ticks_msec()-last_ms>600 and not lockstep
    if lost and not latest.is_empty():
        pause_input()
        raw = {}
    radio.refresh(raw)
    if radio.disconnected:
        pause_input()
        axes = Vector4.ZERO
        notice = "Controller lost   /   K  Keyboard      F1  Select device"
    elif not setup.visible and not conditions.visible and not hangar.visible and not debrief.visible:
        for action in radio.edges(): command(action)
    setup.update_view()
    if not latest.is_empty():
        display_pose(dt)
        field.update_wind(latest.wind,latest.t)
        aircraft.visible = true
        aim(dt)
    flight_log.record(latest)
    watch_for_end()
    var listener := camera.global_position.distance_to(aircraft.global_position) if not latest.is_empty() else 0.0
    audio.follow(latest, not lost and not paused and not launcher.visible and not latest.get("paused",true) and not latest.get("done",false), dt, listener, chase or special=="onboard")
    hud.refresh(latest,chase,lost)
    hud.show_input(radio,held,notice,mode,paused)
    if not latest.is_empty():
        # Tail in aircraft-local Godot axes: about 0.45 span behind the CG.
        effects.follow(aircraft.to_global(Vector3(0,0.02,0.45)*latest.span),not latest.wow and not latest.done and not latest.paused,latest.span,dt,camera.global_position)
    for e in audio.events:
        if e=="thump": effects.touchdown(aircraft.global_position)
        elif e=="crash": effects.crash(aircraft.global_position)
    audio.events.clear()
    if not latest.is_empty(): hud.show_weather(latest,station,chase,zoom,{"onboard":"Onboard","orbit":"Orbit"}.get(special,""))
    if smoke: smoke.test(self)

func display_pose(dt):
    # Render between packets using a short buffer. Simulation and control
    # events always see the newest 120 Hz state, including pause and impacts.
    aircraft.apply(latest)
    if latest.done or latest.paused or paused or samples.size()<2:
        render_clock=latest.t
        return
    var desired = latest.t-0.035
    if render_clock<0 or abs(render_clock-desired)>.12:
        render_clock=desired
    else:
        render_clock+=dt*clampf(1.+(desired-render_clock)*3.,.90,1.10)
    render_clock=clampf(render_clock,samples[0].t,latest.t)
    for i in range(1,samples.size()):
        var a=samples[i-1]
        var b=samples[i]
        if b.t<render_clock: continue
        var u=clampf((render_clock-a.t)/maxf(b.t-a.t,.00001),0,1)
        aircraft.position=Airframe.vec(a.pos).lerp(Airframe.vec(b.pos),u)
        aircraft.basis=Airframe.attitude(a.phi,a.theta,a.psi).slerp(Airframe.attitude(b.phi,b.theta,b.psi),u)
        break

func aim(dt):
    var span: float = latest.span
    var target := aircraft.position
    var goal_fov: float
    camera.near = 0.02 if special=="onboard" else 0.12
    if special=="onboard":
        # FPV eye just above the wing root, looking along the fuselage with a
        # slight down tilt, as an RC FPV camera is usually mounted.
        camera.position = target + aircraft.basis*(Vector3(0,0.115,-0.10)*span)
        camera.basis = aircraft.basis*Basis(Vector3.RIGHT,deg_to_rad(-3))
        camera.fov = clampf(78.0/zoom,20,100)
        snap_view = false
        return
    if special in ["orbit","showcase"]:
        if special=="showcase": orbit_yaw += dt*0.18
        var d := 2.6*span*orbit_distance/zoom
        var offset := Vector3(sin(orbit_yaw)*cos(orbit_pitch),sin(orbit_pitch),cos(orbit_yaw)*cos(orbit_pitch))*d
        var goal := target+offset
        goal.y = maxf(goal.y,0.25)
        camera.position = goal if snap_view else camera.position.lerp(goal,1.-exp(-dt*10.))
        camera.fov = 50.0 if special=="showcase" else 45.0
        snap_view = false
        if (target-camera.position).length_squared()>0.0001:
            camera.look_at(target,Vector3.UP)
            # Behind the launcher panel, keep the aircraft in the open right side.
            if special=="showcase": camera.rotate_object_local(Vector3.UP,deg_to_rad(17))
        return
    if chase:
        var forward := -aircraft.basis.z
        # Through a vertical loop retain the camera's azimuth at the poles.
        if absf(forward.y)<0.96 and not latest.paused and not latest.done:
            var goal := Vector3(-forward.x,0,-forward.z).normalized()
            var angle := behind.signed_angle_to(goal,Vector3.UP)
            behind = behind.rotated(Vector3.UP,clampf(angle*(1.0-exp(-dt*3)),-dt*2.8,dt*2.8))
        camera.position = target + (behind*2.4+Vector3.UP*0.34)*span
        camera.position.y=maxf(camera.position.y,.22)
        goal_fov = 38.0/zoom
    else:
        # The eye stays at its station. Tracking changes only orientation and FOV.
        camera.position = [Vector3(-6.5,1.62,-3.0),Vector3(-6.6,1.62,-62),Vector3(-6.6,1.62,-115),Vector3(-1.52*span,.52*span,-span)][station]
        var distance := maxf(.01,camera.position.distance_to(target))
        goal_fov = rad_to_deg(2*atan(.72*span/distance))*pow(maxf(1,distance/(2.1*span)),.30)/zoom
    goal_fov=clampf(goal_fov,1.05,88)
    if snap_view:
        camera.fov=goal_fov
        snap_view=false
    else:
        camera.fov=lerpf(camera.fov,goal_fov,1.-exp(-dt*12.))
    var direction=target-camera.position
    if direction.length_squared()<.000001: return
    direction=direction.normalized()
    var side=direction.cross(Vector3.UP)
    if side.length_squared()<.002:
        side=camera.basis.x.slide(direction)
    if side.length_squared()>.000001:
        camera.look_at(target,side.normalized().cross(direction))
