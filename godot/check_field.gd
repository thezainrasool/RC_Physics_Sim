extends SceneTree
# Render identical JSBSim snapshots using the actual main scene, camera and HUD.
# Call via tests/render_field.py with a real display or virtual X server.
var app
var records: FileAccess
var destination: String
var last_case := ""

func _initialize():
    var args = OS.get_cmdline_user_args()
    records = FileAccess.open(args[0], FileAccess.READ)
    destination = args[1]
    call_deferred("start")

func start():
    app = load("res://scenes/Main.tscn").instantiate()
    root.add_child(app)
    app.set_process(false)
    app.set_physics_process(false)
    render_next()

func render_next():
    var line = records.get_line()
    if line.is_empty():
        quit(0)
        return
    var s = JSON.parse_string(line)
    if last_case!=s.case: app.behind=Vector3.BACK
    last_case=s.case
    if app.chase!=s.chase: app.snap_view=true
    app.latest=s
    app.aircraft.apply(s)
    app.aircraft.visible=true
    app.chase=s.chase
    app.aim(1.0/24)
    app.field.update_wind(s.wind,s.t)
    app.hud.refresh(s,s.chase,false)
    app.hud.show_weather(s,app.station,s.chase,app.zoom)
    await RenderingServer.frame_post_draw
    var frame = root.get_texture().get_image()
    if frame.save_jpg(destination.path_join("%04d.jpg" % int(s.frame)),0.98)!=OK:
        quit(2)
        return
    call_deferred("render_next")
