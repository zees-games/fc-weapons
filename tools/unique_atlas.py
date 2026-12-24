"""Moves a gun whose tiling materials share texels (drum_shotgun) onto one atlas where every face owns its texels, so
tools/edge_wear.py can paint wear along its edges. All meshes are unwrapped together, the base colour (with its factor),
roughness-metal and normal of every material are baked across, and the materials keep their names and share the three images.
  blender -b --factory-startup -P tools/unique_atlas.py -- <in .glb> <out .glb> <image prefix> [px]
Then tools/rebake_atlas.py <in .glb> <out .glb>, which fills the space between the islands without crossing them."""
import math
import os
import sys
import tempfile

import bpy

src, out, prefix = sys.argv[sys.argv.index("--") + 1:][:3]
rest = sys.argv[sys.argv.index("--") + 4:]
PX = int(rest[0]) if rest else 2048
MARGIN = 1  # each object's margin is painted over the islands of the objects baked before it

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(src))
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 4
scene.render.bake.margin = MARGIN
objects = [o for o in bpy.data.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for ob in objects:
    ob.select_set(True)
    old = ob.data.uv_layers[0]
    old.name = "tiling"
    ob.data.uv_layers["tiling"].active_render = True
    ob.data.uv_layers.active = ob.data.uv_layers.new(name="atlas")
bpy.context.view_layer.objects.active = objects[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0015, area_weight=0.3)
bpy.ops.object.mode_set(mode="OBJECT")

materials = {s.material for ob in objects for s in ob.material_slots}


def feed(tree, socket):
    """What drives [socket]: its link's source, or a node holding its value."""
    if socket.links:
        return socket.links[0].from_socket
    node = tree.nodes.new("ShaderNodeCombineColor")
    value = socket.default_value
    for i in range(3):
        node.inputs[i].default_value = value[i] if hasattr(value, "__len__") else value
    return node.outputs[0]


def bake(name, kind):
    image = bpy.data.images.new("%s_%s" % (prefix, name), PX, PX, alpha=False)
    image.colorspace_settings.name = "sRGB" if name == "baseColor" else "Non-Color"
    undo = []
    for mat in materials:
        tree = mat.node_tree
        target = tree.nodes.new("ShaderNodeTexImage")
        target.image = image
        tree.nodes.active = target
        if kind != "EMIT":
            continue
        bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
        output = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
        emit = tree.nodes.new("ShaderNodeEmission")
        if name == "baseColor":
            tree.links.new(feed(tree, bsdf.inputs["Base Color"]), emit.inputs["Color"])
        else:
            orm = tree.nodes.new("ShaderNodeCombineColor")
            orm.inputs[0].default_value = 1.0
            tree.links.new(feed(tree, bsdf.inputs["Roughness"]), orm.inputs[1])
            tree.links.new(feed(tree, bsdf.inputs["Metallic"]), orm.inputs[2])
            tree.links.new(orm.outputs[0], emit.inputs["Color"])
        tree.links.new(emit.outputs[0], output.inputs["Surface"])
        undo.append((tree, bsdf, output))
    bpy.ops.object.bake(type=kind, use_clear=True, margin=MARGIN)
    for tree, bsdf, output in undo:
        tree.links.new(bsdf.outputs[0], output.inputs["Surface"])
    path = os.path.join(tempfile.mkdtemp(), image.name + ".png")
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()
    saved = bpy.data.images.load(path)
    saved.name = image.name + "_"
    image.name = "baked_" + name
    saved.name = "%s_%s" % (prefix, name)
    saved.colorspace_settings.name = image.colorspace_settings.name
    return saved


maps = {"baseColor": bake("baseColor", "EMIT"), "metallicRoughness": bake("metallicRoughness", "EMIT"), "normal": bake("normal", "NORMAL")}
for mat in materials:
    tree = mat.node_tree
    tree.nodes.clear()
    output = tree.nodes.new("ShaderNodeOutputMaterial")
    bsdf = tree.nodes.new("ShaderNodeBsdfPrincipled")
    tree.links.new(bsdf.outputs[0], output.inputs[0])
    tex = {}
    for name, image in maps.items():
        tex[name] = tree.nodes.new("ShaderNodeTexImage")
        tex[name].image = image
    split = tree.nodes.new("ShaderNodeSeparateColor")
    normal = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(tex["baseColor"].outputs[0], bsdf.inputs["Base Color"])
    tree.links.new(tex["metallicRoughness"].outputs[0], split.inputs[0])
    tree.links.new(split.outputs[1], bsdf.inputs["Roughness"])
    tree.links.new(split.outputs[2], bsdf.inputs["Metallic"])
    tree.links.new(tex["normal"].outputs[0], normal.inputs["Color"])
    tree.links.new(normal.outputs[0], bsdf.inputs["Normal"])
for ob in objects:
    ob.data.uv_layers["atlas"].active_render = True
    ob.data.uv_layers.remove(ob.data.uv_layers["tiling"])
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format="GLB", export_yup=True, export_texcoords=True,
    export_normals=True, export_materials="EXPORT", export_image_format="JPEG", export_jpeg_quality=92)
print("WROTE", out)
