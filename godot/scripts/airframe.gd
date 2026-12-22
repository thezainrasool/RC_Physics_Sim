extends Node3D

var visual = preload("res://plane_visual.gd").new()
var model: Node3D
var disc: MeshInstance3D

static func vec(a: Array) -> Vector3:
    return Vector3(a[0],a[1],a[2])

static func attitude(phi: float, theta: float, psi: float) -> Basis:
    return Basis(Vector3.UP,-psi)*Basis(Vector3.RIGHT,theta)*Basis(Vector3.FORWARD,phi)

func load_aircraft(id: String) -> bool:
    if not id.is_valid_filename(): return false
    var base := "res://jsbsim_root/aircraft/"+id+"/"
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_file(ProjectSettings.globalize_path(base+id+".glb"),state) != OK:
        return false
    model = doc.generate_scene(state)
    if not model: return false
    add_child(model)
    for child in model.find_children("*","ImporterMeshInstance3D",true,false):
        var mesh_node := MeshInstance3D.new()
        mesh_node.mesh = child.mesh.get_mesh()
        mesh_node.transform = child.transform
        var old_name = child.name
        child.replace_by(mesh_node)
        child.free()
        mesh_node.name = old_name
    var hinges = JSON.parse_string(FileAccess.get_file_as_string(base+"hinges.json"))
    if not hinges is Dictionary: return false
    visual.bind(model, hinges)
    for key in hinges:
        if not visual.nodes[key] is MeshInstance3D: return false
    if visual.nodes.has("propeller"):
        var prop = visual.nodes.propeller
        var bounds: AABB = prop.get_aabb()
        var radius := maxf(bounds.size.y,bounds.size.z)*0.5
        var blur := CylinderMesh.new()
        blur.top_radius = radius
        blur.bottom_radius = radius
        blur.height = 0.002
        var mat := StandardMaterial3D.new()
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.albedo_color = Color(0.15,0.19,0.22,0.18)
        blur.material = mat
        disc = MeshInstance3D.new()
        disc.mesh = blur
        disc.position = prop.position
        disc.rotation.z = PI/2
        disc.visible = false
        disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        model.add_child(disc)
    return true

func apply(s: Dictionary):
    position = vec(s.pos)
    basis = attitude(s.phi,s.theta,s.psi)
    model.position = -(model.basis*vec(s.cg))
    visual.rpm_phase = s.phase
    visual.update_from_properties({
        "fcs/left-aileron-pos-rad":s.ail, "fcs/right-aileron-pos-rad":s.right,
        "fcs/elevator-pos-rad":s.ele, "fcs/rudder-pos-rad":s.rud,
        "propulsion/engine[0]/propeller-rpm":s.rpm},0.0)
    if disc:
        disc.visible = absf(s.rpm)>1800
        visual.nodes.propeller.visible = not disc.visible
