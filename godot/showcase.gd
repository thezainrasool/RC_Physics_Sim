extends SceneTree
# Scripted trailer, rendered in game time with Godot's movie writer. Run via
#   python run_sim.py --record trailer.avi
# The host runs in lockstep, so the result plays in real time however slowly
# this machine renders. Timeline in seconds of game time.
var app
var frame := 0
var done := {}
const FPS := 30.0

func _initialize():
    call_deferred("start")

func start():
    app = load("res://scenes/Main.tscn").instantiate()
    app.prefs.path = "user://showcase-settings.cfg"
    root.add_child(app)
    app.prefs.values.merge({"view":"chase","case":"takeoff","preset":0,"aircraft":"aeroscout_s2","fullscreen":false}, true)
    app.open_launcher()
    process_frame.connect(tick)

func once(key: String, at: float) -> bool:
    if done.has(key) or frame/FPS < at: return false
    done[key] = true
    return true

func tick():
    frame += 1
    var t := frame/FPS
    if once("rascal", 2.0):
        app.launcher.choice.model = "rascal"
        app.launcher.refresh_card()
    if once("back", 3.2):
        app.launcher.choice.model = "aeroscout_s2"
        app.launcher.refresh_card()
    if once("fly", 4.5):
        app.launcher.choice.merge({"case":"takeoff","view":"chase","preset":0}, true)
        app.launcher.go()
    if once("smoke", 10.5):
        app.command(KEY_T)
        app.command(KEY_4)
    if once("watch", 12.3):
        app.station = 0
        app.command(KEY_V)   # midfield pilot station: see the smoke loop
    if once("roll", 16.5):
        app.command(KEY_5)
        app.command(KEY_B)
    if once("orbit", 20.5):
        app.command(KEY_O)
    if done.has("orbit") and not done.has("land"):
        app.orbit_yaw += 0.9/FPS
    if once("land", 26.5):
        app.command(KEY_T)
        app.station = 3
        app.command(KEY_V)   # runway threshold
        app.command(KEY_3)
    if once("hangar", 35.5):
        app.command(KEY_ESCAPE)
    if t > 39.0:
        DirAccess.remove_absolute(app.prefs.path)
        quit()
