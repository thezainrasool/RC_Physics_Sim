extends Node
# Procedural field audio (v0.8a, effects added in v1.1). Everything is
# synthesised here, so there are no sound files to license. It reads the
# newest host state only and never feeds back into the simulation. Works with
# the Dummy driver in headless runs.
#   motor   blade-pass tone + brushless whine, follows RPM and throttle (load)
#   wind    filtered noise, airspeed on board, field wind at the pilot station
#   rumble  wheels on the ground, follows ground speed
#   horn    stall warning near the stall angle while airborne
#   thump   touchdown, scaled by sink rate
#   crash   impact burst on a collision
#   click   UI feedback
# Sounds from the aircraft fall off with distance from the listener.
const RATE := 22050.0
const POLE_PAIRS := 7.0
var player := AudioStreamPlayer.new()
var playback: AudioStreamGeneratorPlayback
var phase := 0.0
var whine := 0.0
var horn_phase := 0.0
var horn_clock := 0.0
var noise := 0.0
var brown := 0.0
var rpm := 0.0
var load := 0.0
var airspeed := 0.0
var ground := 0.0
var field_wind := 0.0
var distance := 0.0
var onboard := false
var stalling := false
var active := false
var master := 0.8
var motor_gain := 0.8
var wind_gain := 0.6
var effects_gain := 0.8
var stall_horn := true
var mute := false
var blades := 2
# One-shot envelopes (seconds remaining and strength).
var thump_t := 0.0
var thump_amp := 0.0
var crash_t := 0.0
var click_t := 0.0
var last_wow := true
var last_collision := ""
var last_epoch := -1
var events := []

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
    effects_gain = s.get("effects", 0.8)
    stall_horn = s.get("stall_horn", true)
    mute = s.mute

func click():
    click_t = 0.018

# Smooth toward the newest state so 60 Hz packets do not zipper the tone.
# listener: distance from the camera to the aircraft; on_board: chase/FPV.
func follow(state: Dictionary, running: bool, dt: float, listener := 0.0, on_board := true):
    active = running and not state.is_empty()
    onboard = on_board
    distance = listener
    var k := 1.0 - exp(-dt * 8.0)
    var target_rpm: float = state.get("rpm", 0.0) if active else 0.0
    var target_load: float = state.get("thr", 0.0) if active else 0.0
    var target_air: float = state.get("speed", 0.0) if active else 0.0
    var wow: bool = state.get("wow", true)
    var target_ground: float = state.get("ground_speed", 0.0) if active and wow else 0.0
    rpm = lerpf(rpm, target_rpm, k)
    load = lerpf(load, target_load, k)
    airspeed = lerpf(airspeed, target_air, k)
    ground = lerpf(ground, target_ground, k)
    var w = state.get("wind", [0.0, 0.0, 0.0])
    field_wind = lerpf(field_wind, Vector2(w[0], w[1]).length() if active else 0.0, k)
    stalling = active and not wow and state.get("speed", 0.0) > 0.5 and state.get("alpha", 0.0) >= state.get("stall", 90.0) - 1.0
    detect(state)

func detect(state: Dictionary):
    if state.is_empty(): return
    var epoch = state.get("epoch", 0)
    var wow: bool = state.get("wow", true)
    var collision: String = state.get("collision", "")
    if epoch != last_epoch or state.get("t", 0.0) < 0.3:
        # New flight or reset: re-arm without firing.
        last_epoch = epoch
        last_wow = wow
        last_collision = collision
        return
    if wow and not last_wow:
        var sink: float = 0.0
        var td = state.get("stats", {}).get("touchdown")
        if td is Dictionary: sink = td.get("sink", 0.5)
        thump_amp = clampf(0.35 + sink / 2.5, 0.35, 1.0)
        thump_t = 0.35
        events.append("thump")
    if collision != "" and last_collision == "":
        crash_t = 1.4
        events.append("crash")
    last_wow = wow
    last_collision = collision

func falloff() -> float:
    if onboard: return 1.0
    return clampf(8.0 / maxf(distance, 8.0), 0.03, 1.0)

func level() -> Vector2:
    # (motor, wind) amplitudes before mixing, for tests and the HUD.
    if mute: return Vector2.ZERO
    var m := clampf(rpm / 12000.0, 0.0, 1.0) * (0.35 + 0.65 * load) * falloff()
    var air := airspeed if onboard else field_wind * 2.0
    var w := clampf(air / 25.0, 0.0, 1.0)
    return Vector2(m * motor_gain, w * w * wind_gain) * master

func _process(_dt):
    if playback == null: return
    var amp := level()
    var fx := 0.0 if mute else effects_gain * master
    var near := falloff()
    var rumble_amp := clampf(ground / 12.0, 0.0, 1.0) * 0.5 * fx * near
    var horn_amp := 0.22 * fx if stalling and stall_horn else 0.0
    var blade_hz := maxf(rpm / 60.0 * blades, 0.0)
    var whine_hz := maxf(rpm / 60.0 * POLE_PAIRS, 0.0)
    var step := blade_hz / RATE
    var wstep := whine_hz / RATE
    var hstep := 2650.0 / RATE
    var dt := 1.0 / RATE
    var frames := playback.get_frames_available()
    for i in range(frames):
        var sample := 0.0
        if blade_hz > 1.0:
            phase = fmod(phase + step, 1.0)
            whine = fmod(whine + wstep, 1.0)
            # Blade-pass fundamental, two harmonics, and a thin motor whine.
            var tone := sin(TAU * phase) * 0.6 + sin(TAU * phase * 2.0) * 0.25 + sin(TAU * phase * 3.0) * 0.15
            sample += (tone + sin(TAU * whine) * 0.12) * amp.x * 0.5
        var white := randf() * 2.0 - 1.0
        noise = noise * 0.97 + white * 0.03
        brown = clampf(brown * 0.995 + white * 0.02, -1.0, 1.0)
        sample += noise * amp.y * 4.0
        if rumble_amp > 0.001:
            sample += brown * rumble_amp * (1.0 + 0.4 * sin(TAU * horn_clock * 9.0))
        if horn_amp > 0.0:
            horn_phase = fmod(horn_phase + hstep, 1.0)
            # 4 Hz beeping square-ish tone.
            if fmod(horn_clock * 4.0, 1.0) < 0.55:
                sample += (1.0 if horn_phase < 0.5 else -1.0) * horn_amp * 0.6
        horn_clock += dt
        if thump_t > 0.0:
            var e := thump_t / 0.35
            sample += (sin(TAU * 72.0 * thump_t) * 0.8 + white * 0.25 * e) * e * e * thump_amp * fx * near * 1.6
            thump_t -= dt
        if crash_t > 0.0:
            var c := crash_t / 1.4
            var crackle := white * (1.0 if randf() < 0.08 else 0.35)
            sample += (crackle * 0.8 + sin(TAU * 45.0 * crash_t) * 0.6) * c * c * fx * near * 1.8
            crash_t -= dt
        if click_t > 0.0:
            sample += sin(TAU * 1250.0 * click_t) * 0.25 * fx * (click_t / 0.018)
            click_t -= dt
        sample = clampf(sample, -1.0, 1.0)
        playback.push_frame(Vector2(sample, sample))
