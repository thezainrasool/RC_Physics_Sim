extends Node3D

var rng := RandomNumberGenerator.new()
var palette := {}

func instance(mesh: Mesh, p: Vector3, color: String) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.mesh = mesh
    if not palette.has(color):
        var mat := StandardMaterial3D.new()
        mat.metallic_specular = 0.0
        mat.albedo_color = Color(color)
        palette[color] = mat
    node.material_override = palette[color]
    node.position = p
    add_child(node)
    return node

func box(p: Vector3,size: Vector3,color: String) -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    return instance(mesh,p,color)

func cone(p: Vector3,r: float,h: float,color: String,top:=0.0) -> MeshInstance3D:
    var mesh := CylinderMesh.new()
    mesh.radial_segments = 9
    mesh.bottom_radius = r
    mesh.top_radius = top
    mesh.height = h
    return instance(mesh,p,color)

func _ready():
    rng.seed = 421
    var world := WorldEnvironment.new()
    var env := Environment.new()
    var sky := Sky.new()
    var clouds = ShaderMaterial.new()
    clouds.shader=preload("res://scripts/sky.gdshader")
    sky.sky_material=clouds
    env.sky = sky
    env.background_mode = Environment.BG_SKY
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("d4e3f4")
    env.ambient_light_energy = 0.47
    env.fog_enabled = true
    env.fog_light_color = Color("a5bcd8")
    env.fog_density = 0.00105
    env.fog_sky_affect = 0.0
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-42, -55, 0)
    sun.light_energy = 0.73
    sun.light_color = Color("fff2db")
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 85.0
    sun.directional_shadow_split_1 = 0.06
    add_child(sun)
    # The visual ground coincides with the JSBSim contact plane at Y = 0.
    # A single mesh prevents distant surfaces from competing in the depth buffer.
    var ground := MeshInstance3D.new()
    ground.name = "Ground"
    var plane := PlaneMesh.new()
    plane.size = Vector2(2800,2800)
    plane.subdivide_width = 63
    plane.subdivide_depth = 63
    ground.mesh = plane
    var material := ShaderMaterial.new()
    material.shader = preload("res://scripts/ground.gdshader")
    ground.material_override = material
    ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(ground)
    # Turn-out markers, an open shelter and the two maintenance hangars.
    for side in [-1,1]:
        for i in range(12):
            box(Vector3(5.2*side,0.06,-i*20),Vector3(.23,.12,.25),"e6a23b")
            box(Vector3(5.2*side,0.135,-i*20),Vector3(.23,.04,.25),"f7f5ee")
    var groups = {}
    var items = JSON.parse_string(FileAccess.get_file_as_string("res://field.json")).objects
    for item in items:
        var pos := Vector3(item.x,0,item.z)
        var h: float = item.height
        match item.name:
            "Hangar":
                box(pos+Vector3.UP*2,Vector3(10,4,13),"bfc9c8")
                for sign_z in [-1,1]:
                    var roof = box(pos+Vector3(0,4.47,sign_z*3.5),Vector3(11,.18,7.12),"415569")
                    roof.rotation.x = sign_z*.145
                box(pos+Vector3(-5.05,1.6,0),Vector3(.18,3.2,9),"425365")
                box(pos+Vector3(-5.1,3.62,0),Vector3(.15,.35,13),"be4928")
                for j in range(-3,4):
                    box(pos+Vector3(-5.15,2.4,j*1.25),Vector3(.05,.61,1.1),"99c0cf")
                    box(pos+Vector3(-5.15,1.6,j*1.25+.59),Vector3(.05,3.2,.055),"253442")
                for sign_z in [-1,1]:
                    for j in range(5):
                        box(pos+Vector3(j*1.9-3.8,2.35,6.52*sign_z),Vector3(1.44,1.14,.06),"496477")
            "Pilot rail":
                for k in [-1,1]:
                    box(pos+Vector3(0,.46,k*1.64),Vector3(.08,.92,.08),"d9e0d8")
                box(pos+Vector3.UP*.94,Vector3(.12,.085,3.4),"dd6c30")
                box(pos+Vector3.UP*.39,Vector3(.06,.055,3.4),"d9e0d8")
            "Club shelter":
                box(pos+Vector3.UP*3,Vector3(5,.28,9),"2b5960")
                for i in [-1,1]:
                    for j in [-1,1]:
                        box(pos+Vector3(i*2,1.5,j*4),Vector3(.15,3,.15),"eae9dd")
                    box(pos+Vector3(0,.85,i*2.0),Vector3(1,.12,3.3),"ab794f")
                    box(pos+Vector3(0,.4,i*2.0),Vector3(.38,.8,2.95),"886546")
            "Windsock":
                cone(pos+Vector3.UP*2.35,.055,4.7,"e5e0ce",.035)
                sock = Node3D.new()
                add_child(sock)
                sock.position=pos+Vector3.UP*4.63
                for j in range(7):
                    var piece = cone(Vector3.ZERO,.23-j*.022,.265,"e74821" if j%2==0 else "fffbee",.208-j*.022)
                    piece.reparent(sock,false)
                    pieces.append(piece)
            "Tree":
                var swatch = rng.randi_range(0,3)
                var tall = rng.randf()<.53
                batch(groups,"trunk",pos+Vector3.UP*h*.24,Vector3(h*.064,h*.48,h*.064))
                if tall:
                    for j in range(3):
                        var d = h*(.49-j*.095)
                        batch(groups,"pine"+str(swatch),pos+Vector3.UP*h*(.41+j*.165),Vector3(d,h*.54,d))
                else:
                    for j in range(4):
                        var offset = Vector3(sin(j*TAU/3)*.112 if j<3 else 0,.57 if j<3 else .78,cos(j*TAU/3)*.112 if j<3 else 0)
                        batch(groups,"leaf"+str(swatch),pos+offset*h,Vector3(.315,.445,.32)*h)
    # A background belt past the flyable boundary. Shared batches retain nine
    # vegetation draw groups even with several hundred distant silhouettes.
    for j in range(860):
        var angle = TAU*j/860.
        var radius = rng.randf_range(457,484)
        var h = rng.randf_range(5,18)+3*sin(angle*13.)
        var d = rng.randf_range(4.0,10.0)
        batch(groups,"pine"+str(j%4),Vector3(cos(angle)*radius,h*.44,sin(angle)*radius-75),Vector3(d,h,d))
    for key in groups:
        var mesh
        var color = "625344"
        if key.begins_with("leaf"):
            mesh = SphereMesh.new()
            mesh.radial_segments=10
            mesh.rings=5
            mesh.height=1
            mesh.radius=.5
            color=["496b45","597e43","36613b","6e8643"][key.right(1).to_int()]
        else:
            mesh = CylinderMesh.new()
            mesh.height=1
            mesh.radial_segments=8
            mesh.bottom_radius=.5
            mesh.top_radius=.29 if key=="trunk" else .01
            if key!="trunk": color=["214f3a","2d5644","275440","365d40"][key.right(1).to_int()]
        var mat=StandardMaterial3D.new()
        mat.albedo_color=Color(color)
        mat.metallic_specular=0.
        mesh.material=mat
        var clump=MultiMeshInstance3D.new()
        clump.multimesh=MultiMesh.new()
        clump.multimesh.transform_format=MultiMesh.TRANSFORM_3D
        clump.multimesh.mesh=mesh
        clump.multimesh.instance_count=groups[key].size()
        for j in range(groups[key].size()):
            clump.multimesh.set_instance_transform(j,groups[key][j])
        add_child(clump)
    skyline()
    update_wind([0,0,0],0)

var sock: Node3D
var pieces = []

func batch(groups,key,p,scale_vec):
    if not groups.has(key): groups[key]=[]
    groups[key].append(Transform3D(Basis.IDENTITY.scaled(scale_vec),p))

func update_wind(ned,t):
    var downwind := Vector3(ned[1],0,-ned[0])
    var strength := downwind.length()
    if strength>.015: sock.basis=Basis(Vector3.UP,atan2(-downwind.z,downwind.x))
    var p := Vector3.ZERO
    var taut = clampf(strength/5.,0,1)
    for j in range(pieces.size()):
        var angle = lerpf(-1.45,-.06,sqrt(taut))-.042*j*(1.-taut)+sin(t*7.2-j*.9)*.085*taut
        var d = Vector3(cos(angle),sin(angle),0)
        pieces[j].position=p+d*.126
        pieces[j].rotation.z=angle-PI/2
        p+=d*.252

func skyline():
    # Three continuous mountain ridges outside the playable field.
    var noise := FastNoiseLite.new()
    noise.seed=908
    noise.frequency=.007
    noise.fractal_octaves=5
    for layer in range(3):
        var surface=SurfaceTool.new()
        surface.begin(Mesh.PRIMITIVE_TRIANGLES)
        var rings=[]
        for j in range(9):
            var ring=[]
            for i in range(540):
                var a=TAU*i/540.
                var r=460+layer*278+j*39.
                var x=cos(a)*r
                var z=sin(a)*r
                var height=(26+layer*31)*(1.+noise.get_noise_2d(x,z)*.88+.27*sin(a*5+layer))*sin(j*PI/8)-4
                ring.append(Vector3(x,height,z-75))
            rings.append(ring)
        for j in range(8):
            for i in range(540):
                var k=(i+1)%540
                for v in [rings[j][i],rings[j+1][i],rings[j][k],rings[j][k],rings[j+1][i],rings[j+1][k]]:
                    surface.add_vertex(v)
        surface.index()
        surface.generate_normals()
        var m=StandardMaterial3D.new()
        m.cull_mode=BaseMaterial3D.CULL_DISABLED
        m.albedo_color=Color(["415d48","435968","536577"][layer])
        m.metallic_specular=0.
        var hills=MeshInstance3D.new()
        hills.mesh=surface.commit()
        hills.material_override=m
        hills.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(hills)
