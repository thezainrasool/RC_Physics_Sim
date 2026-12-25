extends RefCounted

var stage := 0
var initial_model := ""
var step := 0
var pause_start := 0
var start := Time.get_ticks_msec()
var took_shot := false

func key(app,k,down:=true):
    var event := InputEventKey.new()
    event.keycode = k
    event.pressed = down
    app._input(event)

func capture(app,tag):
    var prefix := OS.get_environment("RC_SCREENSHOT")
    if prefix and DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        app.get_viewport().get_texture().get_image().save_png(prefix+tag+".png")

func fail(app,reason):
    printerr("FAIL at stage ",stage," / ",reason)
    app.get_tree().quit(1)

func test(app):
    var s: Dictionary = app.latest
    if Time.get_ticks_msec()-start>30000:
        fail(app,"timeout")
        return
    if s.is_empty(): return
    if s.error:
        fail(app,s.error)
        return
    var frame = app.aircraft
    if (frame.to_global(frame.model.transform*frame.vec(s.cg))-frame.position).length()>0.0001:
        fail(app,"incorrect CG")
        return
    if absf(s.t*120-s.step)>0.0001:
        fail(app,"clock")
        return
    match stage:
        0:
            if s.t<0.35: return
            if not frame.attitude(0,0,0).is_equal_approx(Basis.IDENTITY) or not (frame.attitude(0,0,PI/2)*Vector3.FORWARD).is_equal_approx(Vector3.RIGHT) or (frame.attitude(0.3,0,0)*Vector3.RIGHT).y>=0 or (frame.attitude(0,0.3,0)*Vector3.FORWARD).y<=0:
                fail(app,"orientation")
                return
            initial_model = s.model
            capture(app,"field")
            for k in [KEY_W,KEY_D,KEY_DOWN,KEY_E]: key(app,k)
            step = s.step
            stage = 1
        1:
            if s.step-step<85: return
            if s.rpm<500 or s.ail*s.right>=0 or s.ele>=0 or absf(s.rud)<0.01:
                fail(app,"no control response "+str([s.rpm,s.ail,s.right,s.ele,s.rud]))
                return
            for part in ["aileron_L","aileron_R","elevator","rudder","propeller"]:
                if frame.visual.nodes[part].basis.is_equal_approx(Basis.IDENTITY):
                    fail(app,"static "+part)
                    return
            for k in [KEY_W,KEY_D,KEY_DOWN,KEY_E]: key(app,k,false)
            key(app,KEY_P)
            stage = 2
        2:
            if not s.paused: return
            step = s.step
            pause_start = Time.get_ticks_msec()
            stage = 3
        3:
            if s.step!=step:
                fail(app,"pause drift")
                return
            if Time.get_ticks_msec()-pause_start<350: return
            key(app,KEY_P)
            stage = 4
        4:
            if s.step<step+15: return
            key(app,KEY_R)
            stage = 5
        5:
            if s.t<0.55: return
            if s.thr!=0 or s.speed>0.3 or absf(s.pos[2])>0.25 or not s.wow:
                fail(app,"reset position "+str(s.pos))
                return
            key(app,KEY_C)
            key(app,KEY_1)
            stage = 6
        6:
            if s.t>3.8 and not took_shot:
                took_shot = true
                capture(app,"air")
            if not s.done: return
            print("Takeoff ",s.step," steps, AGL ",s.alt_m," m, position ",s.pos)
            if s.step!=720 or s.pos[2]>-15 or (s.model=="aeroscout_s2" and absf(s.alt_m-12.5715766)>.01):
                fail(app,"takeoff")
                return
            key(app,KEY_2)
            stage = 7
        7:
            if s.t<0.35: return
            step = s.step
            key(app,KEY_SPACE)
            stage = 8
        8:
            if s.case!="manual": return
            if s.step<=step or s.alt_m<25:
                fail(app,"manual handover")
                return
            if s.models.size()>1:
                key(app,KEY_TAB)
                stage = 9
            else:
                finish(app)
        9:
            if s.t<0.55: return
            if s.model==initial_model or s.thr!=0 or s.case!="manual":
                fail(app,"aircraft switch")
                return
            print("Switched to ",s.model," span ",s.span," m")
            finish(app)

func finish(app):
    print("PASS / ",initial_model," / orientation, CG, controls, pause, reset, takeoff, handover")
    stage = 10
    app.get_tree().quit()
