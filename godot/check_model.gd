extends SceneTree
# Run with godot --headless --script godot/check_model.gd -- aircraft/name/name.glb
var errors := 0

func check(ok: bool, message: String):
    if not ok:
        errors += 1
        printerr(message)

func vec(data: Array) -> Vector3:
    return Vector3(data[0], data[1], data[2])

func _initialize():
    call_deferred("verify")

func verify():
    var args := OS.get_cmdline_user_args()
    if args.size()!=1:
        printerr("Provide the GLB path after --")
        quit(2)
        return
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_file(args[0],state)!=OK:
        quit(2)
        return
    var hinges = JSON.parse_string(FileAccess.get_file_as_string(args[0].get_base_dir().path_join("hinges.json")))
    var model := doc.generate_scene(state) as Node3D
    root.add_child(model)
    model.print_tree_pretty()
    print(model.get_child(0).get_class())
    var visual = load(get_script().resource_path.get_base_dir().path_join("plane_visual.gd")).new()
    visual.bind(model,hinges)
    check(model.basis * Vector3.LEFT == Vector3.FORWARD,"North orientation")
    var required = ["wing","fuselage","htail","vtail","aileron_L","aileron_R","elevator","rudder","propeller"]
    if hinges.has("elevator_R"): required.append("elevator_R")
    for key in required:
        var node = model.find_child(key, true, false)
        if node == null or node.mesh == null:
            check(false,"Missing "+key)
            continue
        var actual_mesh = node.mesh.get_mesh() if node.mesh is ImporterMesh else node.mesh
        var vertices = actual_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        check(vertices.size()>0,key+" empty mesh")
        if key in ["wing","fuselage","htail","vtail"]:
            print(key," fixed")
            continue
        if not hinges.has(key):
            check(false,"Missing hinge "+key)
            continue
        var info = hinges[key]
        var start := vec(info.origin)
        var finish := vec(info.end)
        var axis := vec(info.axis)
        var neutral: Transform3D = node.transform
        check(node.position.distance_to(start)<1e-5,key+" pivot")
        var sample := Vector3.ZERO
        for v in vertices:
            if v.cross(axis).length()>sample.cross(axis).length(): sample=v
        for sign_dir in [-1,1]:
            var radians = sign_dir * deg_to_rad(90 if key=="propeller" else info.max_deg)
            visual.set_angle(key,radians)
            check((node.transform*(finish-start)).distance_to(finish)<1e-5,key+" end drift")
            check(node.position.distance_to(start)<1e-5,key+" pivot drift")
            check((node.transform*sample-neutral*sample).length()>0.0001,key+" no motion")
        visual.set_angle(key,0)
        check(node.transform.is_equal_approx(neutral),key+" neutral")
        print(key," hinge checked in both directions")
    print("Godot model check errors = ", errors)
    model.free()
    quit(0 if errors==0 else 1)
