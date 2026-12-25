extends RefCounted
# Real-time integration checks on the shipped AeroScout fixture.
const EXPECTED = {
    "takeoff":[720,12.57158,21.64],
    "cruise":[2160,29.93044,14.13],
    "landing":[4920,0.13992,0.0],
    "loop":[720,35.05025,21.94],
    "barrel_roll":[1200,34.95505,18.43],
}
var index := -1
var started := 0
var count := 0
var inverted := false
var last_step := -1

func fail(app,reason):
    printerr("FAIL ",app.mode," / ",reason)
    app.get_tree().quit(1)

func test(app):
    var now := Time.get_ticks_msec()
    if index<0:
        index = 0
        app.reset(app.DEMOS[index])
        started = now
        return
    var s: Dictionary = app.latest
    if s.is_empty(): return
    if s.paused or s.error or s.case!=app.DEMOS[index] or s.step<last_step:
        fail(app,"state continuity")
        return
    if s.step==last_step: return
    last_step = s.step
    count += 1
    if app.aircraft.basis.y.y < -0.7: inverted = true
    if not s.done: return
    var duration := (now-started)/1000.0
    print(s.case," / ",s.step," steps, ",duration," s wall, ",count," updates, ",s.alt_m," m AGL, ",s.speed," m/s")
    var expected = EXPECTED[s.case]
    if s.step!=expected[0] or absf(s.alt_m-expected[1])>0.02 or absf(s.speed-expected[2])>0.1:
        fail(app,"end state")
        return
    if absf(duration-s.t)>maxf(0.75,s.t*0.05) or count<s.t*12:
        fail(app,"real-time pacing")
        return
    if s.case in ["loop","barrel_roll"] and not inverted:
        fail(app,"mesh never inverted")
        return
    if s.case=="landing" and not s.wow:
        fail(app,"missing ground contact")
        return
    index += 1
    if index==app.DEMOS.size():
        print("PASS / all five live AeroScout cases")
        app.get_tree().quit()
        return
    inverted = false
    count = 0
    last_step = -1
    started = now
    app.reset(app.DEMOS[index])
