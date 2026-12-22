extends SceneTree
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
    root.add_child(app)
    app.set_process(false)
    app.set_physics_process(false)
    app.command(KEY_F2)
    var panel=app.conditions
    check(panel.visible and app.paused,"pause on open")
    panel.load_preset(2)
    check(panel.draft.direction==90 and panel.draft.wind==3,"crosswind preset")
    panel.controls.wind[0].value=4.25
    check(panel.draft.wind==4.25 and app.weather.wind==0,"slider isolation")
    panel.load_preset(3)
    await process_frame
    if DisplayServer.get_name()!="headless" and OS.has_environment("RC_SCREENSHOT"):
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(OS.get_environment("RC_SCREENSHOT")+"weather.png")
    var last=app.epoch
    panel.commit()
    check(not panel.visible and app.epoch==last+1 and app.weather.wind==4,"apply and restart")
    app.command(KEY_F2)
    panel.load_preset(2)
    panel.commit()
    check(app.weather.direction==90,"second edit")
    app.latest={"span":1.095,"paused":false,"done":false}
    app.aircraft.position=Vector3(0,1,0)
    app.aim(.016)
    var eye=app.camera.position
    var fov=app.camera.fov
    app.aircraft.position.z=-200
    for i in range(50): app.aim(.016)
    check(eye==app.camera.position and app.camera.fov<fov,"fixed pilot and auto zoom")
    for i in range(4):
        app.command(KEY_V)
        app.aim(.016)
        check(app.camera.basis.is_finite(),"station "+str(i))
    app.command(KEY_C)
    app.aim(.016)
    check(app.chase and app.camera.position.y>1.,"chase")
    for i in range(50): app.command(KEY_EQUAL)
    check(app.zoom==2.,"zoom in limit")
    for i in range(50): app.command(KEY_MINUS)
    check(app.zoom==.6,"zoom out limit")
    app.command(KEY_0)
    check(app.zoom==1.,"zoom reset")
    app.field.update_wind([0,-3,0],2.0)
    check(app.field.pieces[-1].global_position.x < app.field.sock.global_position.x,"windsock downwind")
    app.field.update_wind([0,0,0],2.)
    check(app.field.pieces[-1].global_position.y < app.field.sock.global_position.y-1.4,"windsock calm")
    print("Field and camera errors = ", errors)
    quit(1 if errors else 0)
