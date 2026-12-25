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

func _ready():
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--aircraft="): model_id = arg.get_slice("=",1)
        if arg.begins_with("--case="): mode = arg.get_slice("=",1)
        if arg=="--verify-demos":
            smoke = preload("res://scripts/verify_demos.gd").new()
        if arg=="--mouse-test":
            smoke = preload("res://scripts/mouse_test.gd").new()
        if arg=="--smoke":
            smoke = preload("res://scripts/smoke.gd").new()
    if smoke: mode = "manual"
    if peer.bind(5005,"127.0.0.1")!=OK or peer.set_dest_address("127.0.0.1",5006)!=OK:
        push_error("Cannot open the local flight link. Close other simulator instances.")
        get_tree().quit(2)
        return
    add_child(field)
    weather=conditions.presets[0].values.duplicate()
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with("--preset="):
            preset=clampi(int(arg.get_slice("=",1)),0,conditions.presets.size()-1)
            weather=conditions.presets[preset].values.duplicate()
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
    conditions.apply_conditions.connect(change_conditions)
    setup.close_setup.connect(close_panel)
    hangar.resume_flight.connect(close_hangar)
    hangar.fly.connect(fly_selection)
    hangar.settings_changed.connect(apply_settings)
    hangar.quit_app.connect(func(): get_tree().quit())
    if smoke:
        radio.path="user://smoke-"+str(OS.get_process_id())+".cfg"
        prefs.path="user://smoke-settings-"+str(OS.get_process_id())+".cfg"
    add_child(audio)
    apply_settings(prefs.load_settings(),false)
    radio.select("keys",radio.load_profile("keys"))
    Input.joy_connection_changed.connect(joy_connection)
    reset(mode)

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
    audio.configure(prefs.values)
    prefs.apply_quality(get_viewport(),prefs.values.quality)
    if persist: prefs.save_settings()

func open_hangar():
    pause_input()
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
    if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and Rect2(448,55,384,32).has_point(event.position):
        edit_conditions()
        return
    if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and Rect2(448,22,384,33).has_point(event.position):
        show_panel()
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
            snap_view=true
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
            chase = not chase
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
        "weather":weather,"receiver":radio.active,"ail":axes.x,"ele":axes.y,"rud":axes.z,"thr":axes.w}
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
    var lost = Time.get_ticks_msec()-last_ms>600
    if lost and not latest.is_empty():
        pause_input()
        raw = {}
    radio.refresh(raw)
    if radio.disconnected:
        pause_input()
        axes = Vector4.ZERO
        notice = "Controller lost   /   K  Keyboard      F1  Select device"
    elif not setup.visible and not conditions.visible and not hangar.visible:
        for action in radio.edges(): command(action)
    setup.update_view()
    if not latest.is_empty():
        display_pose(dt)
        field.update_wind(latest.wind,latest.t)
        aircraft.visible = true
        aim(dt)
    audio.follow(latest, not lost and not paused and not latest.get("paused",true) and not latest.get("done",false), dt)
    hud.refresh(latest,chase,lost)
    hud.show_input(radio,held,notice,mode,paused)
    if not latest.is_empty(): hud.show_weather(latest,station,chase,zoom)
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
