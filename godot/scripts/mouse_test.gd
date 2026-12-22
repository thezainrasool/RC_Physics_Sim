extends RefCounted
# Send synthetic mouse events through the same handler as live input.
var phase := 0
var saw_pitch := false
var saw_roll := false
var peak := 0.0
var start := 0
var log_file: FileAccess
var origin := Vector2(946,416)

func mouse(app,button,down=true):
    var e := InputEventMouseButton.new()
    e.position=origin
    e.button_index=button
    e.pressed=down
    app._input(e)

func pull(app,x,y):
    var e := InputEventMouseMotion.new()
    e.position=origin+Vector2(x,y)
    app._input(e)

func test(app):
    var s = app.latest
    if s.is_empty(): return
    if phase==0:
        app.command(KEY_J)
        app.command(KEY_C)
        if OS.get_environment("RC_MANUAL_LOG")!="":
            log_file=FileAccess.open(OS.get_environment("RC_MANUAL_LOG"),FileAccess.WRITE)
        phase=1
    if log_file:
        var line = s.duplicate()
        line.stick = [app.radio.stick.x, app.radio.stick.y]
        line.dragging = app.radio.dragging
        line.source = app.radio.active
        log_file.store_line(JSON.stringify(line))
    peak = maxf(peak,s.alt_m)
    saw_roll = saw_roll or s.ail>0.002
    saw_pitch = saw_pitch or s.ele< -0.005
    match phase:
        1:
            while app.axes.w < minf(0.79,(s.t-0.5)*0.55):
                var prior = app.axes.w
                mouse(app,MOUSE_BUTTON_WHEEL_UP)
                if app.axes.w<=prior: break
            if s.speed>=10:
                mouse(app,MOUSE_BUTTON_LEFT)
                pull(app,0,22)
                phase=2
        2:
            if s.alt_m>1.5:
                start=s.step
                pull(app,13,14)
                phase=3
        3:
            if s.step>start+32:
                mouse(app,MOUSE_BUTTON_LEFT,false)
                phase=4
        4:
            if s.step>start+105:
                if app.radio.dragging or not saw_pitch or not saw_roll or s.wow or s.thr<.7:
                    printerr("FAIL / mouse did not control the aircraft")
                    app.get_tree().quit(1)
                    return
                if log_file:
                    log_file.close()
                    log_file=null
                app.command(KEY_K)
                phase=5
        5:
            if s.thr==0 and app.radio.active=="keys":
                print("PASS / manual mouse takeoff, pitch, roll, release, keyboard handover. Peak AGL ",peak," m")
                app.get_tree().quit()
    if s.t>9.0:
        printerr("FAIL / mouse flight timed out at phase ",phase)
        app.get_tree().quit(1)
