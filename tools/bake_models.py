"""Bakes the source models into this pack: generic names, muzzle toward -Z, scaled to hand size, origin at the grip.
Run: blender -b -P tools/bake_models.py -- <source dir>... <addons/fc_weapons/assets/models>
Each source file is looked up by name in every source dir (Styloo's zEmission GLB folder, the Polyy packs' models); a missing one is skipped.
The frag, sticky, flash, smoke and incendiary grenades and the knife are own work now (tools/build_thrown_melee.py), the rocket, grenade and quad launchers too (tools/build_launchers.py)."""
import bpy, sys, os, math, mathutils
args = sys.argv[sys.argv.index('--') + 1:]
srcs, dst = args[:-1], args[-1]
# name -> (source file, scale, quarter turns about up so the muzzle ends at -Z, grip point in the source's glTF frame or None to keep its origin)
M = {
    # Empty: smg, rifle, carbine, derringer, battle_rifle and burst_rifle were baked here from the old Styloo and Polyy sources and are now
    # rebuilt by tools/build_sf_rifles.py and tools/build_own_ak.py (CC-BY high-poly models). Add a new source model here.
}


def find(name):
    for d in srcs:
        p = os.path.join(d, name)
        if os.path.exists(p):
            return p
    return None


only = set(filter(None, os.environ.get('AW_ONLY', '').split(',')))  # AW_ONLY=bullpup,marksman bakes just those
for name, (s, sc, rot, grip) in M.items():
    if only and name not in only:
        continue
    path = find(s)
    if path is None:
        print('SKIP', name, s)
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if s.endswith('.obj'):
        bpy.ops.wm.obj_import(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    for o in bpy.data.objects:
        # A node called "world" is trimesh's root frame: measure_sights.py would read the model untransformed.
        if o.name.lower() == 'world':
            o.name = name + '_world'
    top = [o for o in bpy.data.objects if o.parent is None]
    root = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(root)
    for o in top:
        o.parent = root
    root.scale = (sc, sc, sc)
    root.rotation_euler = (0, 0, rot * math.pi / 2)
    if grip is not None:
        # glTF (x, y, z) is Blender (x, -z, y).
        g = mathutils.Vector((grip[0], -grip[2], grip[1])) * sc
        g.rotate(mathutils.Euler((0, 0, rot * math.pi / 2)))
        root.location = -g
    for o in bpy.data.objects:
        o.select_set(False)
    bpy.ops.export_scene.gltf(filepath=os.path.join(dst, name + '.glb'), export_format='GLB', export_apply=False, export_yup=True)
    print('BAKED', name)
