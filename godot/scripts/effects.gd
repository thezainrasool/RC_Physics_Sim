extends Node3D
# v1.1 visual effects, all cosmetic (nothing here reaches the physics):
#   smoke trail   airshow smoke from the tail, toggled with T
#   dust          a puff at the wheels on each touchdown
#   impact        dust and dark smoke where a crash happened
var ribbon := MeshInstance3D.new()
var mesh := ImmediateMesh.new()
var points := []   # [position, age]
var last := Vector3.INF
var width := 0.5
const SPACING := 0.25
const LIFE := 6.0
var dust := CPUParticles3D.new()
var impact := CPUParticles3D.new()
var smoke_on := false

static func soft_dot() -> GradientTexture2D:
    # Round puff: opaque centre fading to a transparent rim.
    var g := Gradient.new()
    g.set_color(0, Color(1, 1, 1, 1))
    g.set_color(1, Color(1, 1, 1, 0))
    g.add_point(0.45, Color(1, 1, 1, 0.7))
    var t := GradientTexture2D.new()
    t.gradient = g
    t.fill = GradientTexture2D.FILL_RADIAL
    t.fill_from = Vector2(0.5, 0.5)
    t.fill_to = Vector2(1.0, 0.5)
    t.width = 64
    t.height = 64
    return t

static func puff_material(color: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
    m.albedo_color = color
    m.albedo_texture = soft_dot()
    m.disable_receive_shadows = true
    # Puffs that pass through a chase camera fade out instead of filling the view.
    m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
    m.distance_fade_min_distance = 1.5
    m.distance_fade_max_distance = 6.0
    return m

static func fade(a: Color) -> Gradient:
    var g := Gradient.new()
    g.set_color(0, a)
    g.set_color(1, Color(a.r, a.g, a.b, 0.0))
    return g

static func life_curve(start: float, peak: float) -> Curve:
    # Grow, then shrink away near the end of life (stands in for a fade).
    var c := Curve.new()
    c.max_value = maxf(peak, 1.0)
    c.add_point(Vector2(0, start))
    c.add_point(Vector2(0.75, peak))
    c.add_point(Vector2(1, 0))
    return c

func setup(p: CPUParticles3D, color: Color, size: float, amount: int, life: float):
    var quad := QuadMesh.new()
    quad.size = Vector2(size, size)
    # Colour and opacity live in the material: per-particle vertex colours
    # flashed black on their first frame in the Compatibility renderer.
    quad.material = puff_material(color)
    p.mesh = quad
    p.amount = amount
    p.lifetime = life
    p.local_coords = false
    p.emitting = false
    p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(p)

func _ready():
    var m := StandardMaterial3D.new()
    m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.vertex_color_use_as_albedo = true
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
    m.distance_fade_min_distance = 1.5
    m.distance_fade_max_distance = 6.0
    ribbon.mesh = mesh
    ribbon.material_override = m
    ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(ribbon)
    setup(dust, Color(0.62, 0.55, 0.42, 0.55), 0.7, 40, 1.4)
    dust.one_shot = true
    dust.explosiveness = 0.9
    dust.direction = Vector3(0, 1, 0)
    dust.spread = 80.0
    dust.initial_velocity_min = 0.6
    dust.initial_velocity_max = 2.2
    dust.gravity = Vector3(0, -0.6, 0)
    dust.scale_amount_curve = life_curve(0.5, 1.8)
    setup(impact, Color(0.18, 0.17, 0.16, 0.75), 1.4, 90, 4.0)
    impact.one_shot = true
    impact.explosiveness = 0.75
    impact.direction = Vector3(0, 1, 0)
    impact.spread = 35.0
    impact.initial_velocity_min = 1.0
    impact.initial_velocity_max = 4.0
    impact.gravity = Vector3(0, 0.6, 0)
    impact.scale_amount_curve = life_curve(0.6, 2.4)

func toggle_smoke() -> bool:
    smoke_on = not smoke_on
    return smoke_on

# Airshow smoke as a camera-facing ribbon: one point every SPACING metres,
# widening and fading with age, so the trail stays continuous at any frame rate.
# tail: world position of the tail; airborne gates new smoke.
func follow(tail: Vector3, airborne: bool, span: float, dt := 1.0/60.0, eye := Vector3.ZERO):
    width = clampf(span * 0.22, 0.15, 0.8)
    for p in points: p[1] += dt
    while not points.is_empty() and points[0][1] > LIFE: points.pop_front()
    if smoke_on and airborne:
        if last == Vector3.INF: last = tail
        var gap := tail.distance_to(last)
        if gap > 40.0: last = tail   # reset or teleport: start a new run
        var n := mini(int(gap / SPACING), 400)
        var dir := (tail - last).normalized() if gap > 0.0 else Vector3.ZERO
        for i in range(1, n + 1):
            points.append([last + dir * SPACING * i, dt * (1.0 - float(i) / n)])
        last += dir * SPACING * n
    else:
        last = Vector3.INF
    while points.size() > 2400: points.pop_front()
    draw(eye)

func draw(eye: Vector3):
    mesh.clear_surfaces()
    if points.size() < 2: return
    mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(points.size() - 1):
        var a: Vector3 = points[i][0]
        var b: Vector3 = points[i + 1][0]
        if a.distance_squared_to(b) > 4.0: continue   # gap between two smoke runs
        var tangent := (b - a).normalized()
        var quad := []
        for j in [i, i + 1]:
            var p: Vector3 = points[j][0] + Vector3(0, 0.06 * points[j][1], 0)
            var age: float = points[j][1] / LIFE
            var side := tangent.cross(eye - p).normalized() * width * (0.4 + 1.8 * age)
            var c := Color(1, 1, 1, 0.5 * (1.0 - age) * minf(1.0, age * 30.0 + 0.3))
            quad.append([p - side, p + side, c])
        for v in [quad[0][0], quad[0][1], quad[1][1], quad[0][0], quad[1][1], quad[1][0]]:
            var k := 0 if v in [quad[0][0], quad[0][1]] else 1
            mesh.surface_set_color(quad[k][2])
            mesh.surface_add_vertex(v)
    mesh.surface_end()

func touchdown(at: Vector3):
    dust.global_position = Vector3(at.x, 0.05, at.z)
    dust.restart()
    dust.emitting = true

func crash(at: Vector3):
    impact.global_position = Vector3(at.x, maxf(at.y, 0.1), at.z)
    impact.restart()
    impact.emitting = true
    dust.global_position = Vector3(at.x, 0.05, at.z)
    dust.restart()
    dust.emitting = true

func clear():
    points.clear()
    last = Vector3.INF
    mesh.clear_surfaces()
