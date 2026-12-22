import bpy, math, sys
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-1])
s = bpy.context.scene
s.render.engine = "CYCLES"
s.cycles.samples = 112
s.cycles.use_denoising = False
s.render.resolution_x = 1450
s.render.resolution_y = 960
s.render.resolution_percentage = 100
s.world = bpy.data.worlds.new("Day")
s.world.use_nodes = True
s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.78, 0.85, 1, 1)
s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.65
# Y up in GLB maps to Z in Blender, Z becomes -Y. Restore structural axes.
for obj in list(s.objects):
    if not obj.parent:
        from mathutils import Matrix

        obj.matrix_world = Matrix.Rotation(-math.pi / 2, 4, "X") @ obj.matrix_world
bpy.context.view_layer.update()
for obj in s.objects:
    if obj.type == "MESH":
        print(
            obj.name,
            obj.matrix_world.translation,
            obj.data.color_attributes.keys(),
            obj.data.materials.keys(),
        )


def aim(obj, where):
    obj.rotation_euler = (
        (Vector(where) - obj.location).to_track_quat("-Z", "Y").to_euler()
    )


bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.1201))
ground = bpy.data.materials.new("Ground")
ground.diffuse_color = (0.56, 0.62, 0.69, 1)
bpy.context.object.data.materials.append(ground)
for pos, energy, size in [((-0.7, 0.3, 2.2), 65, 1.1), ((0.7, -0.9, 1.5), 48, 0.85)]:
    bpy.ops.object.light_add(type="AREA", location=pos)
    l = bpy.context.object
    l.data.energy = energy
    l.data.shape = "DISK"
    l.data.size = size
    aim(l, (0.4, 0, 0))
bpy.ops.object.camera_add(location=(-0.75, -1.65, 0.93))
cam = s.camera = bpy.context.object
cam.data.type = "ORTHO"
cam.data.ortho_scale = 1.29
aim(cam, (0.402, 0, 0.02))
s.render.filepath = "//AeroScout.png"
bpy.ops.render.render(write_still=True)
