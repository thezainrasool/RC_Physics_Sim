extends RefCounted
# Structural (aft, right, up) to Godot (right, up, aft).
const STRUCTURAL_TO_GODOT := Basis(Vector3.BACK,Vector3.RIGHT,Vector3.UP)
var nodes := {}
var hinges := {}
var rpm_phase := 0.0

func bind(model: Node3D, definitions: Dictionary):
    model.basis = STRUCTURAL_TO_GODOT
    nodes.clear()
    hinges = definitions
    rpm_phase = 0
    for key in hinges:
        nodes[key] = model.find_child(key,true,false)

func set_angle(key: String, radians: float):
    var a = hinges[key].axis
    nodes[key].basis = Basis(Vector3(a[0],a[1],a[2]).normalized(),radians)

func update_from_properties(properties: Dictionary, dt: float):
    for key in hinges:
        var info = hinges[key]
        var value = properties.get(info.property,0.0)
        if key=="propeller":
            rpm_phase = fposmod(rpm_phase + value * TAU * dt / 60.0,TAU)
            set_angle(key,rpm_phase)
        else:
            var limit = deg_to_rad(info.max_deg)
            set_angle(key,clamp(value,-limit,limit))
