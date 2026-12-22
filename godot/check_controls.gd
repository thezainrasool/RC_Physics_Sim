extends SceneTree
# Uses isolated profiles. No hardware, settings or user channels are altered.
var failures := 0
var app
var r
var ui

func check(ok, what):
    if not ok:
        failures += 1
        printerr("FAIL ",what)

func shot(name):
    var path = OS.get_environment("RC_SCREENSHOT")
    if path=="" or DisplayServer.get_name()=="headless": return
    await process_frame
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_png(path+name+".png")

func _initialize():
    call_deferred("test")

func test():
    app = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    app.set_process(false)
    app.set_physics_process(false)
    r=app.radio
    r.path="user://test-"+str(OS.get_process_id())+".cfg"
    ui=app.setup
    r.select("keys",r.defaults("keys"))
    var pad = {"name":"Xbox layout  ·  simulated", "guid":"test-xbox", "axes":[0.,0.,0.,0.,0.,0.], "buttons":[]}
    r.devices.pad7=pad
    var idle={"model":"aeroscout_s2","wow":false,"t":.02,"speed":.12,"case":"manual","error":"","done":false,"paused":false,"alpha":90.0,"stall":14.0,"alt_m":.15,"thr":0.0,"rpm":0.0,"pos":[0,0,0]}
    app.hud.refresh(idle,false,false)
    check(app.hud.alert.text=="","false angle alert at idle")
    idle.speed=10
    app.hud.refresh(idle,false,false)
    check(app.hud.alert.text=="HIGH ANGLE OF ATTACK","airborne angle alert")
    app.command(KEY_F1)
    check(app.paused and ui.visible, "panel pauses physics")
    ui.choose("mouse")
    ui.test_mouse=true
    ui.mouse_value=Vector2(0.7,-0.48)
    ui.update_view()
    await shot("mouse")
    ui.apply()
    check(r.active=="mouse" and not ui.visible and app.paused,"save and close")
    app.command(KEY_P)
    var click=InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_LEFT
    click.pressed=true
    click.position=Vector2(820,470)
    app._input(click)
    var motion=InputEventMouseMotion.new()
    motion.position=Vector2(945,600)
    app._input(motion)
    var y = r.fly(Vector4.ZERO,{},1)
    check(y.x>0.55 and y.y< -0.5, "mouse right and pull")
    click.pressed=false
    app._input(click)
    check(r.fly(y,{},1)==Vector4.ZERO, "spring returns")
    click.pressed=true
    click.button_index=MOUSE_BUTTON_WHEEL_UP
    app._input(click)
    check(app.axes.w>0,"wheel power")
    app.command(KEY_K)
    check(app.axes.w==0 and not r.dragging,"keyboard switch neutral")
    app.command(KEY_G)
    check(r.active=="pad7" and app.paused,"gamepad quick selection")
    pad.axes=[0.3,-1.,0.7,0.45,0.,0.]
    check(r.fly(Vector4.ZERO,{},1).w==0,"throttle gate")
    pad.axes[1]=0
    r.fly(Vector4.ZERO,{},1)
    pad.axes[1]=-1
    var z = r.fly(Vector4.ZERO,{},1)
    check(z.w==1 and z.x>0 and z.y<0 and z.z>0,"Mode 2")
    pad.buttons=[9,2]
    var response=r.edges()
    check(response.has(KEY_R) and r.high and r.edges().is_empty(),"edge reset and rate")
    pad.buttons=[1]
    check(r.fly(z,{},1).w==0,"B cuts power")
    var p = r.defaults("pad7",1)
    check(p.channels[1].axis==1 and p.channels[3].axis==3,"Mode 1")
    p.channels[0].axis=0
    check(not r.select("pad7",p),"duplicate axis rejected")
    p.channels[0].axis=2
    p.channels[0].trim=5
    p.channels[0].dead=10
    p.channels[0].expo=50
    p.channels[0].low=40
    p.channels[0].high=80
    check(is_equal_approx(r.curve(.06,p.channels[0],false,false,false),.05),"trim inside dead zone")
    check(is_equal_approx(r.curve(.55,p.channels[0],false,false,false),.175),"expo at half travel")
    check(is_equal_approx(r.curve(1,p.channels[0],false,true,false),.85),"high rate")
    app.command(KEY_F1)
    pad.axes=[-0.34,-0.7,0.82,-0.55,0.,0.]
    ui.update_view()
    await shot("xbox")
    ui.assign_axis(3,5)
    check(ui.draft.channels[3].axis==5 and ui.draft.center_idle and not ui.draft.channels[3].reverse,"RT preset")
    var tx = {"name":"Test radio","guid":"demo","buttons":[],"axes":[0.,1.,0.,0.,0.,0.,0.,0.]}
    r.devices.usb9=tx
    ui.choose("usb9")
    ui.begin_learn(0)
    tx.axes[7]=-0.7
    ui.update_view()
    check(ui.draft.channels[0].axis==7 and ui.draft.channels[0].reverse,"learn eighth axis and reverse")
    tx.axes[7]=0.1
    ui.calibrate()
    ui.calibrate()
    check(not ui.sweep.is_empty(),"reject missing endpoints")
    tx.axes=[-.82,-.9,0.,-.72,0.,0.,0.,-.8]
    ui.update_view()
    tx.axes=[.8,1.,0.,.86,0.,0.,0.,.87]
    ui.update_view()
    tx.axes=[0.,1.,0.,0.,0.,0.,0.,.1]
    ui.calibrate()
    check(ui.draft.channels[0].mid==.1 and ui.draft.channels[0].lo==-.8,"capture asymmetric endpoints")
    ui.draft.reset="+4"
    ui.apply()
    check(r.active=="usb9" and r.load_profile("usb9")==r.profile,"profile persistence")
    check(r.fly(Vector4.ZERO,{},1).is_zero_approx(),"idle and center")
    tx.axes[4]=.9
    check(r.edges()==[KEY_R] and r.edges().is_empty(),"axis reset edge")
    r.refresh({})
    app._physics_process(1.0/120)
    check(app.paused and r.disconnected and app.axes==Vector4.ZERO,"disconnect")
    r.refresh({"usb9":tx})
    app.command(KEY_P)
    check(app.paused,"reconnection cannot resume")
    app.command(KEY_K)
    app.command(KEY_P)
    check(not app.paused and r.active=="keys","explicit keyboard recovery")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(r.path))
    print("Input checks failed = ", failures)
    quit(1 if failures else 0)
