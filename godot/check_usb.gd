extends SceneTree
var app
var phase := 0
var before := 0
var stable := 0
var peak := 0.0
var speed := 0.0
var saw_roll := false
var saw_pitch := false

func _initialize():
    call_deferred("start")

func start():
    app=load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    app.radio.path="user://virtual-"+str(OS.get_process_id())+".cfg"
    process_frame.connect(observe)

func observe():
    var s=app.latest
    if s.is_empty(): return
    match phase:
        0:
            for id in app.radio.devices:
                var pad=app.radio.devices[id]
                if id.begins_with("usb") and pad.name.contains("Virtual") and pad.axes.size()==8:
                    app.switch_to(id)
                    app.command(KEY_P)
                    var flag=FileAccess.open(OS.get_environment("RC_TEST_FLAG"),FileAccess.WRITE)
                    flag.close()
                    phase=1
                    print("Detected ",id," / ",pad.name," / ",pad.axes.size()," axes")
                    return
        1:
            peak=maxf(peak,s.alt_m)
            speed=maxf(speed,s.speed)
            saw_roll=saw_roll or absf(s.ail)>0.002
            saw_pitch=saw_pitch or s.ele< -0.002
            if app.radio.disconnected and s.paused:
                print("Manual flight, peak height ",peak," m AGL, top speed ",speed," m/s")
                if speed<10 or peak<1 or not saw_pitch or not saw_roll or not app.axes.is_zero_approx():
                    printerr("Failed manual flight or disconnect")
                    quit(1)
                phase=2
                before=s.step
                stable=Time.get_ticks_msec()
        2:
            if s.step!=before or not app.paused:
                printerr("Disconnect did not hold position")
                quit(1)
            if Time.get_ticks_msec()-stable>420:
                app.command(KEY_K)
                app.command(KEY_P)
                phase=3
        3:
            if s.step>before and not s.paused:
                print("PASS / hot unplug paused the model, explicit keyboard recovery")
                quit(0)
