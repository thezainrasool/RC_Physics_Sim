extends SceneTree
var app
var stage=0
var checks=0
var begin=0
var tick=-1
var opened=0
var base=0.
func _initialize():
    call_deferred("start")
func start():
    app=load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    begin=Time.get_ticks_msec()
    process_frame.connect(test_link)
func fail(message):
    printerr("FAIL / ",message)
    quit(1)
func test_link():
    if Time.get_ticks_msec()-begin>20000:
        fail("no matching state "+str(stage))
        return
    var s=app.latest
    if s.is_empty(): return
    match stage:
        0:
            if s.t<.4: return
            base=s.density
            app.command(KEY_F2)
            stage=1
        1:
            if not s.paused: return
            tick=s.step
            opened=Time.get_ticks_msec()
            stage=2
        2:
            if s.step!=tick: fail("did not freeze")
            if Time.get_ticks_msec()-opened<330: return
            app.conditions.load_preset(2)
            app.conditions.commit()
            stage=3
        3:
            if s.t<.2: return
            if abs(s.wind[1]+3.)>.01 or not app.hud.conditions_label.text.contains("090°"):
                fail("wrong wind")
                return
            if app.field.pieces[-1].global_position.x>=app.field.sock.global_position.x:
                fail("windsock")
                return
            print("Crosswind / ",s.wind,"  ",app.hud.conditions_label.text)
            app.command(KEY_F2)
            app.conditions.load_preset(4)
            app.conditions.commit()
            stage=4
        4:
            if s.t<.5: return
            if s.density>base-.2 or abs(s.alt_m-.14)>.02: fail("elevation or density")
            print("Hot and high / ",s.density," kg/m3, ",s.alt_m," m AGL")
            app.command(KEY_2)
            stage=5
        5:
            if s.t<.7: return
            if s.weather.elevation!=1800 or s.alt_m<28: fail("settings did not persist")
            else:
                print("PASS / live weather, pause, restart, station height and case switching")
                quit()
