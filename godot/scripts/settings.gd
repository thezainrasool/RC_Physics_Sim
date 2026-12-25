extends RefCounted
# v0.8a persisted user settings. Automated runs pass a private path so they
# never read or overwrite the user's file.
const DEFAULTS = {
    "master": 0.8, "motor": 0.8, "wind": 0.6, "mute": false,
    "quality": "high",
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
    for k in ["master","motor","wind"]: values[k]=clampf(float(values[k]),0.0,1.0)
    if values.quality not in ["high","low"]: values.quality="high"
    return values

func save_settings() -> int:
    var cfg := ConfigFile.new()
    for k in values: cfg.set_value("settings",k,values[k])
    return cfg.save(path)

# Low-cost graphics: no MSAA, lower 3D resolution, no fog.
static func apply_quality(viewport: Viewport, quality: String):
    var low := quality=="low"
    viewport.msaa_3d = Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X
    viewport.scaling_3d_scale = 0.75 if low else 1.0
