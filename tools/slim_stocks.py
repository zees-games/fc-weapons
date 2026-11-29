"""Slims a baked gun's rear section (its stock or buffer) in place: behind z0 (metres behind the grip) the cross-section shrinks
toward the bore line by sxy and the length by lz, blended in so there is no step. A stock drawn at a view's close range is the biggest
thing on screen; this keeps the gun's grip, muzzle and sight line where they were, so the measured numbers stay.
name:u:factor scales a whole gun.
Run: blender -b -P tools/slim_stocks.py -- <addons/fc_weapons/assets/models> name:z0:sxy:lz[:bore_y] ..."""
import bpy, sys, os
args = sys.argv[sys.argv.index('--') + 1:]
dst = args[0]
for spec in args[1:]:
    p = spec.split(':')
    if p[1] == 'u':    # name:u:factor, the whole gun (parts and marks) scaled about the grip
        f = float(p[2])
        bpy.ops.wm.read_factory_settings(use_empty=True)
        path = os.path.join(dst, p[0] + '.glb')
        bpy.ops.import_scene.gltf(filepath=path)
        for o in [o for o in bpy.data.objects if o.parent is None]:
            o.location *= f
            o.scale *= f
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_apply=False, export_yup=True)
        print('SCALED', p[0], f)
        continue
    name, z0, sxy, lz = p[0], float(p[1]), float(p[2]), float(p[3])
    bore = float(p[4]) if len(p) > 4 else 0.1
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path = os.path.join(dst, name + '.glb')
    bpy.ops.import_scene.gltf(filepath=path)
    big = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    zmax = max(-(big.matrix_world @ v.co).y for v in big.data.vertices)
    inv = big.matrix_world.inverted()
    for v in big.data.vertices:
        w = big.matrix_world @ v.co            # glTF (x, y, z) is Blender (x, -z, y)
        z = -w.y
        if z <= z0:
            continue
        t = min(1.0, (z - z0) / max(0.04, (zmax - z0) * 0.35))
        t = t * t * (3 - 2 * t)
        k = 1.0 + (sxy - 1.0) * t
        w.x *= k
        w.z = bore + (w.z - bore) * k
        w.y = -(z0 + (z - z0) * (1.0 + (lz - 1.0) * t))
        v.co = inv @ w
    for o in bpy.data.objects:
        o.select_set(False)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_apply=False, export_yup=True)
    print('SLIMMED', name, 'rear was', round(zmax, 3))
