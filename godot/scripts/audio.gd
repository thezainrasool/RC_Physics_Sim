extends Node
# v0.8a procedural field audio. Motor tone follows the host's propeller RPM and
# throttle (load); wind noise follows true airspeed. Audio reads the newest
# state only and never feeds back into the simulation. Works with the Dummy
# driver in headless runs.
const RATE := 22050.0
var player := AudioStreamPlayer.new()
var playback: AudioStreamGeneratorPlayback
var phase := 0.0
var noise := 0.0
var rpm := 0.0
var load := 0.0
var airspeed := 0.0
var active := false
var master := 0.8
var motor_gain := 0.8
var wind_gain := 0.6
var mute := false
var blades := 2

func _ready():
    var gen := AudioStreamGenerator.new()
    gen.mix_rate = RATE
    gen.buffer_length = 0.12
    player.stream = gen
    add_child(player)
    player.play()
    playback = player.get_stream_playback()

func configure(s: Dictionary):
    master = s.master
    motor_gain = s.motor
    wind_gain = s.wind
    mute = s.mute

# Smooth toward the newest state so 60 Hz packets do not zipper the tone.
func follow(state: Dictionary, running: bool, dt: float):
    active = running and not state.is_empty()
    var k := 1.0 - exp(-dt * 8.0)
    var target_rpm: float = state.get("rpm", 0.0) if active else 0.0
    var target_load: float = state.get("thr", 0.0) if active else 0.0
    var target_air: float = state.get("speed", 0.0) if active else 0.0
    rpm = lerpf(rpm, target_rpm, k)
    load = lerpf(load, target_load, k)
    airspeed = lerpf(airspeed, target_air, k)

func level() -> Vector2:
    # Returns (motor, wind) amplitudes before mixing, for tests and the HUD.
    if mute: return Vector2.ZERO
    var m := clampf(rpm / 12000.0, 0.0, 1.0) * (0.35 + 0.65 * load)
    var w := clampf(airspeed / 25.0, 0.0, 1.0)
    return Vector2(m * motor_gain, w * w * wind_gain) * master

func _process(_dt):
    if playback == null: return
    var amp := level()
    var blade_hz := maxf(rpm / 60.0 * blades, 0.0)
    var step := blade_hz / RATE
    var frames := playback.get_frames_available()
    for i in range(frames):
        phase = fmod(phase + step, 1.0)
        var tone := 0.0
        if blade_hz > 1.0:
            # Blade-pass fundamental plus two harmonics, slightly buzzy.
            tone = sin(TAU * phase) * 0.6 + sin(TAU * phase * 2.0) * 0.25 + sin(TAU * phase * 3.0) * 0.15
        noise = noise * 0.97 + (randf() * 2.0 - 1.0) * 0.03
        var sample := clampf(tone * amp.x * 0.5 + noise * amp.y * 4.0, -1.0, 1.0)
        playback.push_frame(Vector2(sample, sample))
