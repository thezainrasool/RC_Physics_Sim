extends RefCounted
# Persisted user settings (v0.8a, launcher choices added in v1.1). Automated
# runs pass a private path so they never read or overwrite the user's file.
const VIEWS = ["pilot","chase","onboard","orbit"]
const CASES = ["manual","takeoff","cruise","landing","loop","barrel_roll"]
const DEFAULTS = {
    "master": 0.8, "motor": 0.8, "wind": 0.6, "effects": 0.8, "mute": false,
    "stall_horn": true, "quality": "high", "fullscreen": true,
    "aircraft": "", "case": "manual", "preset": 0, "view": "pilot", "station": 0,
    "endurance": 0.25, "reduce_motion": false,
}
var path := "user://settings.cfg"
var values := DEFAULTS.duplicate()

func load_settings() -> Dictionary:
    values = DEFAULTS.duplicate()
    var cfg := ConfigFile.new()
    if cfg.load(path)==OK:
        for k in DEFAULTS:
            var v = cfg.get_value("settings",k,DEFAULTS[k])
            if typeof(v)==typeof(DEFAULTS[k]) or (typeof(DEFAULTS[k])==TYPE_FLOAT and typeof(v)==TYPE_INT):
                values[k]=v
    for k in ["master","motor","wind","effects"]: values[k]=clampf(float(values[k]),0.0,1.0)
    if values.quality not in ["high","low"]: values.quality="high"
    if values.view not in VIEWS: values.view="pilot"
    if values.case not in CASES: values.case="manual"
    values.preset=clampi(int(values.preset),0,4)
    values.station=clampi(int(values.station),0,3)
    values.endurance=clampf(float(values.endurance),0.0,10.0)
    if not str(values.aircraft).is_valid_filename(): values.aircraft=""
    return values

func save_settings() -> int:
    var cfg := ConfigFile.new()
    for k in values: cfg.set_value("settings",k,values[k])
    return cfg.save(path)

# Low-cost graphics: no MSAA, lower 3D resolution.
static func apply_quality(viewport: Viewport, quality: String):
    var low := quality=="low"
    viewport.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
    viewport.scaling_3d_scale = 0.75 if low else 1.0

static func apply_window(fullscreen: bool):
    if DisplayServer.get_name()=="headless": return
    DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
