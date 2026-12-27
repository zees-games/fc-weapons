"""Turns a downloaded rifle into a pack model: one gun, moving parts as nodes (body, magazine, bolt, charging_handle, trigger),
muzzle -Z, origin at the top of the pistol grip, real length, one non-overlapping unmirrored UV atlas with 4096 base colour,
metallic-roughness and normal maps baked from the source materials plus edge wear, cavity shade, roughness variation and grain.
Run: blender -b --factory-startup -P tools/build_modern_rifles.py -- <gun> <source scene.gltf> <out.glb> [--parts]
`--parts` only prints the loose pieces of every mesh in the gun frame (to write a recipe's boxes), no bake.
The sight marks are added afterwards by tools/add_sights.py; tools/texture_tiers.py makes the lower tiers."""
import math, os, re, sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

TEX = int(os.environ.get('BMR_TEX', '4096'))
MAX_TRIS = 70000
# length: metres over what is kept. muzzle: the source axis the barrel points along. trigger: the object whose centre places
# the origin (top of the grip is 35 mm behind it and 5 mm under it), or grip: that point in the levelled, scaled, turned frame.
# drop: object name patterns left out. cut: node -> boxes in source axes; a loose piece inside becomes that node ('drop' removes it). parts: node -> object name patterns. boxes: node -> [(x0, x1, y0, y1, z0, z1)] in the
# gun frame (muzzle +Y, Z up): a loose piece wholly inside goes to the node. gain: base colour gain. pbr: material name pattern
# -> (metallic, roughness) for sources without those maps. col: material name pattern -> linear base colour read off reference
# photos, where the source's flat colour is not the real finish.
FDE = (0.275, 0.181, 0.093)
GUN_BLACK = (0.019, 0.019, 0.021)
STEEL = (0.061, 0.060, 0.058)
RECIPES = {
    'm4a1': {'length': 0.84, 'muzzle': '+Y', 'trigger': r'^part\.013_low_', 'gain': 1.0,
             'drop': (r'^(?!rear sight).*\.001_M', r'\.002_M', r'^shell', r'^bullet'),
             'parts': {'magazine': (r'^magazine_', r'^follower_'), 'bolt': (r'^bolt_',), 'charging_handle': (r'^charging handle_', r'^latch_'), 'iron_rear': (r'^rear sight',),
                       'trigger': (r'^part\.013_low_',)}},
    'ak12': {'length': 0.94, 'muzzle': '-Y', 'trigger': r'^trigger_', 'gain': 1.7,
             'parts': {'magazine': (r'^magazine_',), 'bolt': (r'^bolt_',), 'trigger': (r'^trigger_',)}},
    'hk416a5': {'length': 0.90, 'muzzle': '-X', 'trigger': r'^trigger', 'gain': 1.0, 'rails': [(-28.6, -6.6, 1.92, 18.2)],
                # spare magazine and loose rounds lie beside the gun (y >= 4)
                'cut': {'drop': [(-100, 100, 4, 100, -100, 100)], 'magazine': [(-5.8, 2.7, -1.2, 1.1, 0.0, 17.4)],
                        'trigger': [(5.4, 6.7, -0.4, 0.4, 10.5, 14.1)], 'bolt': [(-4.2, 5.1, -1.11, 1.11, 17.1, 19.5)],
                        'charging_handle': [(10.7, 14.5, -3.8, 3.8, 19.75, 20.7)],
                        'iron_rear': [(7.4, 13.4, -3.9, 3.9, 21.78, 26.0)]},
                'parts': {'magazine': (r'^magazine',), 'bolt': (r'^bolt',), 'trigger': (r'^trigger',), 'charging_handle': (r'^charging',), 'iron_rear': (r'^iron_rear',)}},
    'aug_a3': {'length': 0.79, 'muzzle': '+X', 'trigger': r'^trigger', 'gain': 1.0, 'drop': (r'Object023_02',),
               # the fitted scope (above the rail) and the vertical foregrip are optics / underbarrel slots, so they go
               'cut': {'drop': [(-100, 100, -100, 100, 12.05, 100), (20.0, 27.5, -3.0, 3.0, -11.5, 5.0)],
                       'magazine': [(-19.9, -9.4, -1.7, 1.7, -11.7, 8.9)], 'trigger': [(2.5, 5.3, -0.9, 0.9, 2.0, 5.0)],
                       'charging_handle': [(14.6, 18.1, 1.7, 5.3, 8.1, 11.8)]},
               'parts': {'magazine': (r'^magazine',), 'trigger': (r'^trigger',), 'charging_handle': (r'^charging',)}},
    # the source lays out a long and a short configuration side by side with a scope, mount and loose rounds: keep the long rifle
    'rfb': {'length': 0.85, 'muzzle': '+Y', 'trigger': r'^trigger', 'gain': 1.0, 'drop': (r'^Object_(16|18|2\d|3\d|4\d)$',),
            'cut': {'trigger': [(-0.128, -0.11, -0.025, 0.015, -0.025, 0.015)], 'charging_handle': [(-0.175, -0.095, 0.105, 0.135, 0.055, 0.09)]},
            'parts': {'magazine': (r'^Object_50',), 'trigger': (r'^trigger',), 'charging_handle': (r'^charging',)}},
    # the source carries a PSO scope on a side mount: drop both, keep the rifle's own iron sights
    'vss': {'length': 0.89, 'muzzle': '-X', 'trigger': r'^trigger', 'gain': 1.0, 'pitch': 0.0,
            'drop': (r'^Object_(14|16|18|20|22|24|41|57|59|61|63|65|67|69)$',), 'cut': {},
            'faces': {'trigger': [(-55, 14, -14, 10, 183, 262)]},
            'parts': {'magazine': (r'^Object_26',), 'trigger': (r'^trigger',)}},
    # scope, bipod, lenses and the folded rear sight go: irons are added on the rail
    'g28': {'length': 1.08, 'muzzle': '+X', 'trigger': r'^trigger', 'gain': 2.2, 'pitch': 0.0, 'by_sat': True, 'neg_normals': True,
            'drop': (r'^Object_(10|12|14|16)$',),
            'cut': {'drop': [(0.0, 1.3, -0.4, 0.4, 1.84, 2.3)], 'trigger': [(1.3, 1.7, -0.1, 0.1, -0.3, 0.4)],
                    'charging_handle': [(-0.3, 0.45, -0.7, 0.7, 1.6, 1.9)]},
            'parts': {'magazine': (r'^Object_6',), 'bolt': (r'^Object_8',), 'trigger': (r'^trigger',),
                      'charging_handle': (r'^charging',)}},
    # Mk 17: FDE polymer lower, stock and grip, FDE anodised upper, black steel barrel group. Spare magazine and loose rounds go
    'scar_h': {'length': 0.96, 'muzzle': '+X', 'trigger': r'^Object_42$', 'gain': 1.0, 'pitch': 0.0,
               'drop': (r'^Object_(8|9|11|12|34|35|36|37)$',),
               'parts': {'magazine': (r'^Object_3[12]$',), 'trigger': (r'^Object_42$',), 'iron_rear': (r'^Object_1[67]$',),
                         'bolt': (r'^Object_54$',)},
               'pbr': {r'^h-235_polymer': (0.0, 0.55), r'^h-267_polymer': (0.0, 0.55), r'^h-267(\.\d+)?$': (0.45, 0.42),
                       r'^h-190': (0.7, 0.4), r'^polymer': (0.0, 0.55), r'^resin': (0.0, 0.6), r'^stell': (0.9, 0.35)},
               'col': {r'^h-2(35|67)': FDE, r'^(h-190|polymer|resin)': GUN_BLACK, r'^stell': STEEL}},
    # XM7: coyote cerakote upper and handguard, brown polymer lower furniture, black barrel parts. Loose rounds, sight and can go
    'm7': {'length': 0.87, 'muzzle': '+X', 'trigger': r'^Object_25$', 'gain': 1.0, 'pitch': 0.0,
           'drop': (r'^Object_(4|5|6|13|14|15|58|59|60|61|63|64)$',),
           'parts': {'magazine': (r'^Object_(8|9|10|11)$',), 'trigger': (r'^Object_25$',), 'bolt': (r'^Object_17$',)},
           'pbr': {r'^cerakote': (0.45, 0.45), r'^coyote_tan': (0.45, 0.45), r'^coyote_brown': (0.0, 0.55),
                   r'^anodised': (0.75, 0.42), r'^resin': (0.0, 0.6), r'^nylon': (0.0, 0.65)},
           'col': {r'^(cerakote|coyote_tan)': (0.262, 0.172, 0.088), r'^coyote_brown': (0.165, 0.100, 0.048), r'^aluminium': (0.10, 0.10, 0.105),
                   r'^(anodised|resin)': GUN_BLACK}},
    # tan cerakote upper, lower, handguard and brace, black controls and barrel parts, aluminium STANAG. Spare magazines and loose rounds go
    'mcx_rattler': {'length': 0.62, 'muzzle': '-Y', 'trigger': r'^Cube\.012_', 'gain': 1.0, 'pitch': 0.0,
                    'drop': (r'^Cube\.0(06|18)_', r'^Cylinder\.00[79]_'),
                    'parts': {'magazine': (r'^Cube\.002_',), 'trigger': (r'^Cube\.012_',), 'bolt': (r'^Cube\.003_(finish\.001|plasticb)',),
                              'charging_handle': (r'^Cube\.017_',), 'iron_rear': (r'^Cube\.015_', r'^Cylinder\.008_')},
                    'pbr': {r'^finish\.00[34]$': (0.45, 0.45), r'^finish(\.00[12])?$': (0.7, 0.42), r'^(plasticb|polymer)': (0.0, 0.58),
                            r'^aluminium': (0.75, 0.42)},
                    'col': {r'^finish\.00[34]$': (0.262, 0.172, 0.088), r'^(finish(\.00[12])?$|plasticb|polymer)': GUN_BLACK,
                            r'^aluminium': (0.10, 0.10, 0.105)}},
    # Sage EBR: black anodised chassis, parkerised M14 receiver and barrel, black polymer handguard and grip. The chambered round goes
    'mk14_ebr': {'length': 0.95, 'muzzle': '+Y', 'trigger': r'^Object_12$', 'gain': 1.0, 'pitch': 0.0,
                 'drop': (r'^Object_(70|71|72)$',),
                 'parts': {'magazine': (r'^Object_32$',), 'trigger': (r'^Object_12$',), 'bolt': (r'^Object_28$',),
                           'iron_rear': (r'^Object_(22|24|26)$',)},
                 'pbr': {r'^finish_chassis': (0.7, 0.46), r'^finish_bright': (0.9, 0.34), r'^finish(2)?$': (0.8, 0.52),
                         r'^polymer': (0.0, 0.6)},
                 'col': {r'^finish_chassis': (0.022, 0.022, 0.025), r'^finish_bright': (0.085, 0.082, 0.078),
                         r'^finish(2)?$': (0.048, 0.052, 0.046), r'^polymer': GUN_BLACK}},
    # SR-25 carbine: black anodised receivers and rail, parkerised barrel and magazine. The trigger is welded into a lower object.
    'sr25': {'length': 0.96, 'muzzle': '+Y', 'trigger': r'^trigger', 'gain': 1.0, 'pitch': 0.0,
             'cut': {'trigger': [(-0.004, 0.004, -0.046, -0.028, -0.082, -0.048)]},
             'parts': {'magazine': (r'^Object_4(\.|$)',), 'trigger': (r'^trigger',), 'bolt': (r'^Object_6(\.|$)',),
                       'charging_handle': (r'^Object_11(\.|$)',), 'iron_rear': (r'^Object_(29|31)(\.|$)',)},
             'pbr': {r'^finish': (0.7, 0.44), r'^metal_dark': (0.85, 0.48), r'^metal_bright': (0.95, 0.3),
                     r'^metal_magazine': (0.8, 0.5), r'^polymer': (0.0, 0.6), r'^material': (0.7, 0.45)},
             'col': {r'^(finish|material)': (0.024, 0.024, 0.027), r'^metal_dark': (0.040, 0.040, 0.042),
                     r'^metal_bright': (0.16, 0.155, 0.145), r'^metal_magazine': (0.055, 0.058, 0.055), r'^polymer': GUN_BLACK}},
    # Bren 2 in 7.62x39: the 5.56 source with its magazine bent to the deeper curve of that cartridge. Black upper, grey
    # polymer lower, grip and stock, black magazine, dark steel barrel.
    'bren2': {'length': 0.89, 'muzzle': '-X', 'grip': (0.0, -0.313, 0.691), 'gain': 1.0, 'pitch': 0.0,
              'remat': {r'^556': 'mag_polymer'}, 'bend': {'magazine': (1.5, 1.12)},
              'parts': {'magazine': (r'^556',), 'iron_rear': (r'^Back IronSight',)},
              'boxes': {'trigger': [(-0.009, 0.005, 0.02, 0.05, -0.013, 0.024)],
                        'charging_handle': [(-0.04, -0.012, 0.065, 0.325, 0.045, 0.075)]},
              'pbr': {r'^Material\.002': (0.7, 0.44), r'^Material\.003': (0.85, 0.45), r'^Material\.001': (0.6, 0.45),
                      r'^Material$': (0.0, 0.6), r'^mag_': (0.0, 0.55)},
              'col': {r'^Material\.00[12]': (0.022, 0.022, 0.025), r'^Material\.003': (0.050, 0.050, 0.052),
                      r'^Material$': (0.052, 0.055, 0.045), r'^mag_': GUN_BLACK}},
    # FAMAS G2, derived from a CC BY low-poly FAMAS F1: the F1's 25-round magazine, spare magazine and loose rounds are
    # dropped, a 30-round STANAG magazine and the G2's full-hand trigger guard are modelled by famas_g2() below.
    'famas_g2': {'length': 0.757, 'muzzle': '+X', 'trigger': r'^Object_28$', 'gain': 1.0, 'pitch': 0.0,
                 'drop': (r'^Object_(4|5|7|9|10|12|13|14|26)$',), 'add': 'famas_g2',
                 'parts': {'magazine': (r'^g2_mag',), 'trigger': (r'^Object_28$',), 'charging_handle': (r'^Object_20$',)},
                 'pbr': {r'^h-190': (0.6, 0.48), r'^stell': (0.9, 0.34), r'^polymer': (0.0, 0.6), r'^mag_': (0.75, 0.46)},
                 'col': {r'^h-190': (0.024, 0.025, 0.024), r'^stell': (0.090, 0.088, 0.084), r'^polymer': GUN_BLACK,
                         r'^mag_': (0.085, 0.087, 0.084)}},
    # MPX: black hard-anodised receiver and handguard, black polymer furniture. The spare magazine and loose rounds are dropped.
    'mpx': {'length': 0.66, 'muzzle': '+X', 'trigger': r'^Object_21$', 'gain': 1.0, 'pitch': 0.0,
            'drop': (r'^Object_(4|8|9|10)$',),
            'parts': {'magazine': (r'^Object_6$',), 'trigger': (r'^Object_21$',), 'bolt': (r'^Object_34$',),
                      'charging_handle': (r'^Object_23$',), 'iron_rear': (r'^Object_38$',)},
            'pbr': {r'^anodised': (0.75, 0.42), r'^polyamide': (0.0, 0.6)},
            'col': {r'^anodised': (0.030, 0.030, 0.033), r'^polyamide': GUN_BLACK}},
}


def args():
    a = sys.argv[sys.argv.index('--') + 1:]
    return a[0], a[1], a[2], '--parts' in a


def world_verts(obs):
    return [v.co for o in obs for v in o.data.vertices]


def bounds(vs):
    return Vector(map(min, zip(*vs))), Vector(map(max, zip(*vs)))


def load(rec, src):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    obs = []
    for o in list(bpy.context.scene.objects):
        if o.type == 'MESH' and not any(re.search(p, o.name) for p in rec.get('drop', ())):
            obs.append(o)
    for o in obs:
        m = o.matrix_world.copy()
        o.data = o.data.copy()
        o.data.transform(m)
        if m.determinant() < 0:
            o.data.flip_normals()
        if rec.get('neg_normals'):  # the source ships its shading normals pointing inwards
            o.data.normals_split_custom_set([tuple(-n.vector) for n in o.data.corner_normals])
    for o in obs:
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        for pat, name in rec.get('remat', {}).items():  # a part that shares a material with metal but is another finish
            if re.search(pat, o.name):
                m = o.data.materials[0].copy()
                m.name = name
                o.data.materials[0] = m
    for o in list(bpy.data.objects):
        if o not in obs:
            bpy.data.objects.remove(o, do_unlink=True)
    obs = globals()[rec['add']](obs) if 'add' in rec else obs
    obs = cut(rec, obs) if 'cut' in rec else obs
    return rails(rec, obs) if 'rails' in rec else obs


def sweep(name, path, half_d, half_w, mat, y=0.0, off=0.0):
    """A chamfered bar along `path` (x, z points): `half_d` in the path's plane, `half_w` across it, shifted `off`
    along the in-plane normal and `y` sideways."""
    c = min(half_d, half_w) * 0.35
    prof = [(-half_d + c, -half_w), (half_d - c, -half_w), (half_d, -half_w + c), (half_d, half_w - c),
            (half_d - c, half_w), (-half_d + c, half_w), (-half_d, half_w - c), (-half_d, -half_w + c)]
    bm = bmesh.new()
    rings = []
    for i, (x, z) in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
        t = Vector((b[0] - a[0], 0.0, b[1] - a[1])).normalized()
        n = Vector((-t.z, 0.0, t.x))
        rings.append([bm.verts.new(Vector((x, y + w, z)) + n * (d + off)) for d, w in prof])
    for a, b in zip(rings, rings[1:]):
        for j in range(len(prof)):
            bm.faces.new((a[j], a[(j + 1) % len(prof)], b[(j + 1) % len(prof)], b[j]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def smooth_path(pts, steps=5):
    """Catmull-Rom through `pts`."""
    pts = [Vector(p) for p in pts]
    q = [pts[0]] + pts + [pts[-1]]
    out = [pts[0]]
    for a, b, c, d in zip(q, q[1:], q[2:], q[3:]):
        for k in range(1, steps + 1):
            t = k / steps
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return [(v.x, v.y) for v in out]


def famas_g2(obs):
    """The G2's parts in the F1 source's units (1 = 100 mm, muzzle +X, up +Z)."""
    polymer = next(o for o in obs if o.name == 'Object_32').data.materials[0]
    alloy = polymer.copy()
    alloy.name = 'mag_alloy'
    mag = smooth_path([(-1.775, 0.30), (-1.775, -0.10), (-1.773, -0.50), (-1.74, -0.90), (-1.66, -1.28), (-1.54, -1.62)])
    parts = [sweep('g2_mag', mag, 0.315, 0.108, alloy)]
    for side in (-1, 1):  # the two pressed stiffening ribs on each face
        for off in (-0.13, 0.11):
            parts.append(sweep('g2_mag_rib', mag[10:], 0.035, 0.012, alloy, y=side * 0.110, off=off))
    (x0, z0), (x1, z1) = mag[-2], mag[-1]
    t = Vector((x1 - x0, z1 - z0)).normalized()
    plate = [(x1 - t.x * 0.02, z1 - t.y * 0.02), (x1 + t.x * 0.09, z1 + t.y * 0.09)]
    parts.append(sweep('g2_mag_plate', plate, 0.345, 0.125, polymer))
    guard = smooth_path([(-0.62, -1.00), (-0.20, -1.075), (0.30, -1.02), (0.72, -0.82), (0.99, -0.50), (1.10, -0.15), (1.13, 0.14)])
    parts.append(sweep('g2_guard', guard, 0.042, 0.105, polymer))
    return obs + parts


def rails(rec, obs):
    """Picatinny side rails the source's slotted handguard lacks, in source units: (x0, x1, side face y, centre z).
    Their source UVs sit on a blank patch of the gun's own metal, so the bake treats them like the rest."""
    host = max(obs, key=lambda o: len(o.data.polygons))
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(host.data.uv_layers[0].name)

    def bar(x0, x1, side, face, profile):
        ends = [[bm.verts.new((x, side * (face + y), z)) for y, z in profile] for x in (x0, x1)]
        n = len(profile)
        fs = [bm.faces.new((ends[0][i], ends[0][(i + 1) % n], ends[1][(i + 1) % n], ends[1][i])) for i in range(n)]
        fs += [bm.faces.new(ends[0]), bm.faces.new(ends[1])]
        for f in fs:
            for lp in f.loops:
                lp[uv].uv = ((760 + (lp.vert.co.x - x0) * 6) / 4096, 1 - (2230 + (lp.vert.co.z % 2.0) * 24 + abs(lp.vert.co.y) * 3) / 4096)
    for x0, x1, face, zc in rec['rails']:
        for side in (-1, 1):
            bar(x0, x1, side, face, [(-0.12, zc - 0.68), (0.2, zc - 0.68), (0.2, zc + 0.68), (-0.12, zc + 0.68)])
            x = x0 + 0.25
            while x + 0.4 < x1:  # MIL-STD-1913: 10 mm pitch, 4.75 mm teeth, 45 degree flanks
                bar(x, x + 0.4, side, face, [(0.2, zc - 0.68), (0.34, zc - 0.88), (0.45, zc - 0.88), (0.56, zc - 0.7),
                                             (0.56, zc + 0.7), (0.45, zc + 0.88), (0.34, zc + 0.88), (0.2, zc + 0.68)])
                x += 0.83
            for x in (x0 + 0.1, x1 - 0.1):  # the retaining screws at the ends
                bar(x - 0.22, x + 0.22, side, face, [(0.2, zc - 0.22), (0.4, zc - 0.22), (0.4, zc + 0.22), (0.2, zc + 0.22)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.025, segments=1, affect='EDGES', profile=0.5, clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new('siderails')
    bm.to_mesh(me)
    bm.free()
    me.materials.append(host.data.materials[0])
    ob = bpy.data.objects.new('siderails', me)
    bpy.context.scene.collection.objects.link(ob)
    return obs + [ob]


def cut(rec, obs):
    out = []
    for o in obs:
        where = {}
        for faces, lo, hi in pieces(o):
            node = next((n for n, boxes in rec['cut'].items() if any(lo.x >= b[0] and hi.x <= b[1] and lo.y >= b[2] and
                         hi.y <= b[3] and lo.z >= b[4] and hi.z <= b[5] for b in boxes)), '')
            where.setdefault(node, set()).update(faces)
        # a part welded into its receiver: move the faces wholly inside the box
        for node, boxes in rec.get('faces', {}).items():
            for p in o.data.polygons:
                vs = [o.data.vertices[v].co for v in p.vertices]
                if any(all(b[0] <= v.x <= b[1] and b[2] <= v.y <= b[3] and b[4] <= v.z <= b[5] for v in vs) for b in boxes):
                    for faces in where.values():
                        faces.discard(p.index)
                    where.setdefault(node, set()).add(p.index)
        for node, faces in where.items():
            if node == 'drop' or not faces:
                continue
            c = o.copy()
            c.data = o.data.copy()
            bm = bmesh.new()
            bm.from_mesh(c.data)
            bm.faces.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in faces], context='FACES')
            bm.to_mesh(c.data)
            bm.free()
            bpy.context.scene.collection.objects.link(c)
            c.name = node or o.name
            print('CUT', node or 'body', o.name[:24], len(faces))
            out.append(c)
        bpy.data.objects.remove(o, do_unlink=True)
    return out


def apply(obs, m):
    for o in obs:
        o.data.transform(m)
        o.data.update()


def to_gun_frame(rec, obs):
    turn = {'-Y': Matrix.Rotation(math.pi, 4, 'Z'), '+Y': Matrix.Identity(4), '-X': Matrix.Rotation(-math.pi / 2, 4, 'Z'),
            '+X': Matrix.Rotation(math.pi / 2, 4, 'Z')}[rec['muzzle']]
    apply(obs, turn)
    # Level on the barrel: the centres of a slice at the muzzle and of one a little behind it.
    vs = world_verts(obs)
    lo, hi = bounds(vs)
    n = hi.y - lo.y

    def centre(a, b):
        s = [v for v in vs if a <= v.y <= b]
        l, h = bounds(s)
        return (l + h) / 2
    if 'pitch' in rec:
        pitch = math.radians(rec['pitch'])  # a long plain tube has no vertices to level on
    else:
        front, back = centre(hi.y - 0.012 * n, hi.y), centre(hi.y - 0.085 * n, hi.y - 0.065 * n)
        pitch = math.atan2(front.z - back.z, front.y - back.y)
    print('PITCH', round(math.degrees(pitch), 2))
    apply(obs, Matrix.Rotation(-pitch, 4, 'X'))
    lo, hi = bounds(world_verts(obs))
    s = rec['length'] / (hi.y - lo.y)
    apply(obs, Matrix.Scale(s, 4))
    if 'trigger' in rec:
        t = [o for o in obs if re.search(rec['trigger'], o.name)]
        l, h = bounds(world_verts(t))
        c = (l + h) / 2
        grip = Vector((c.x, c.y - 0.035, c.z - 0.005))
    else:
        grip = Vector(rec['grip'])
    # The barrel on x = 0.
    vs = world_verts(obs)
    lo, hi = bounds(vs)
    bl, bh = bounds([v for v in vs if v.y > hi.y - 0.012])
    grip.x = (bl.x + bh.x) / 2
    apply(obs, Matrix.Translation(-grip))
    print('SCALE', round(s, 6), 'GRIP', [round(c, 4) for c in grip], 'BORE_Z', round((bl.z + bh.z) / 2 - grip.z, 4))


def pieces(o):
    """Face index lists of the loose pieces, joined by vertex position (the source splits vertices at UV seams)."""
    me = o.data
    key = {}
    ids = []
    for v in me.vertices:
        ids.append(key.setdefault((round(v.co.x, 5), round(v.co.y, 5), round(v.co.z, 5)), len(key)))
    par = list(range(len(key)))

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    for p in me.polygons:
        r = find(ids[p.vertices[0]])
        for v in p.vertices[1:]:
            par[find(ids[v])] = r
    out = {}
    for p in me.polygons:
        out.setdefault(find(ids[p.vertices[0]]), []).append(p.index)
    res = []
    for faces in out.values():
        vs = [me.vertices[v].co for f in faces for v in me.polygons[f].vertices]
        res.append((faces, *bounds(vs)))
    return res


def split(rec, obs):
    groups = {}
    for o in obs:
        base = next((n for n, pats in rec.get('parts', {}).items() if any(re.search(p, o.name) for p in pats)), 'body')
        face_part = [base] * len(o.data.polygons)
        for faces, lo, hi in pieces(o):
            for node, boxes in rec.get('boxes', {}).items():
                if any(lo.x >= b[0] and hi.x <= b[1] and lo.y >= b[2] and hi.y <= b[3] and lo.z >= b[4] and hi.z <= b[5] for b in boxes):
                    for f in faces:
                        face_part[f] = node
        used = sorted(set(face_part))
        for node in used:
            c = o.copy()
            c.data = o.data.copy()
            bpy.context.scene.collection.objects.link(c)
            if len(used) > 1:
                bm = bmesh.new()
                bm.from_mesh(c.data)
                bm.faces.ensure_lookup_table()
                bmesh.ops.delete(bm, geom=[f for f in bm.faces if face_part[f.index] != node], context='FACES')
                bm.to_mesh(c.data)
                bm.free()
            groups.setdefault(node, []).append(c)
        bpy.data.objects.remove(o, do_unlink=True)
    out = []
    for node, objs in sorted(groups.items()):
        uv = objs[0].data.uv_layers[0].name if objs[0].data.uv_layers else 'UVMap'
        for c in objs:
            if not c.data.uv_layers:
                c.data.uv_layers.new(name=uv)
            c.data.uv_layers[0].name = 'src'
        bpy.ops.object.select_all(action='DESELECT')
        for c in objs:
            c.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = ob.data.name = node
        out.append(ob)
    return out


def bend(o, k, widen):
    """Curves a magazine forward along its drop (offset k * depth^2) and makes it `widen` times deeper front to back."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for _ in range(3):  # enough rings along the drop to take the curve
        long = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) > 0.015]
        if long:
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1, use_grid_fill=True)
    top = max(v.co.z for v in bm.verts)
    ys = [v.co.y for v in bm.verts if v.co.z > top - 0.05]
    c = (min(ys) + max(ys)) / 2
    for v in bm.verts:
        d = max(0.0, top - 0.04 - v.co.z)  # straight inside the well
        a = math.atan(2 * k * d)
        dy = (v.co.y - c) * widen
        v.co.y = c + dy * math.cos(a) + k * d * d
        v.co.z += dy * math.sin(a)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def atlas(obs):
    total = sum(tris(o) for o in obs)
    if total > MAX_TRIS:
        for o in obs:
            m = o.modifiers.new('d', 'DECIMATE')
            m.ratio = MAX_TRIS / total
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier='d')
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:
        o.data.uv_layers[0].active_render = True
        layer = o.data.uv_layers.new(name='atlas')
        o.data.uv_layers.active = layer
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.0012, rotate=True, margin_method='ADD')
    bpy.ops.object.mode_set(mode='OBJECT')
    for o in obs:
        u = np.array([d.uv for d in o.data.uv_layers['atlas'].data])
        print('NODE', o.name, 'tris', tris(o), 'uv', u.min(0).round(3).tolist(), u.max(0).round(3).tolist(),
              'bounds', [[round(c, 3) for c in b] for b in bounds(world_verts([o]))])


class Graph:
    def __init__(self, mat):
        self.t = mat.node_tree

    def node(self, kind, **kw):
        n = self.t.nodes.new(kind)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def link(self, a, b):
        if isinstance(a, bpy.types.NodeSocket):
            self.t.links.new(a, b)
        else:
            b.default_value = a

    def math(self, op, a, b=0.0, clamp=False):
        n = self.node('ShaderNodeMath', operation=op, use_clamp=clamp)
        self.link(a, n.inputs[0])
        self.link(b, n.inputs[1])
        return n.outputs[0]

    def mix(self, blend, fac, a, b):
        n = self.node('ShaderNodeMix', data_type='RGBA', blend_type=blend, clamp_factor=True)
        self.link(fac, n.inputs[0])
        self.link(a, n.inputs[6])
        self.link(b, n.inputs[7])
        return n.outputs[2]

    def noise(self, pos, scale, detail=4.0):
        n = self.node('ShaderNodeTexNoise')
        self.link(pos, n.inputs['Vector'])
        n.inputs['Scale'].default_value = scale
        n.inputs['Detail'].default_value = detail
        return n.outputs['Fac']

    def ramp(self, v, a, b):
        n = self.node('ShaderNodeMapRange', clamp=True)
        self.link(v, n.inputs['Value'])
        n.inputs['From Min'].default_value = a
        n.inputs['From Max'].default_value = b
        return n.outputs['Result']


def source(sock):
    if sock.is_linked:
        return sock.links[0].from_socket
    v = sock.default_value
    return v if isinstance(v, float) else tuple(v)


def wire(rec, mat):
    """Returns (graph, emission colour socket for base colour, the one for ORM, principled shader socket)."""
    g = Graph(mat)
    for n in mat.node_tree.nodes:
        if n.type in ('UVMAP', 'NORMAL_MAP'):
            n.uv_map = 'src'
    bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    col, rough, metal = source(bsdf.inputs['Base Color']), source(bsdf.inputs['Roughness']), source(bsdf.inputs['Metallic'])
    geo = g.node('ShaderNodeNewGeometry')
    pos = geo.outputs['Position']
    for pat, rgb in rec.get('col', {}).items():
        if re.search(pat, mat.name):
            flat = g.node('ShaderNodeRGB')
            flat.outputs[0].default_value = rgb + (1.0,)
            col = flat.outputs[0]
    for pat, (m, r) in rec.get('pbr', {}).items():
        if re.search(pat, mat.name):
            lum = g.node('ShaderNodeRGBToBW')
            g.link(col, lum.inputs[0])
            metal, rough = m, g.math('ADD', r, g.math('MULTIPLY', g.math('SUBTRACT', 0.08, lum.outputs[0]), 0.5), True)
    if rec.get('by_sat'):
        # only a colour map in the source: coloured parts are the painted polymer, grey ones the phosphated metal
        hsv = g.node('ShaderNodeSeparateColor', mode='HSV')
        g.link(col, hsv.inputs[0])
        paint = g.ramp(hsv.outputs[1], 0.25, 0.45)
        metal = g.math('MULTIPLY', 0.75, g.math('SUBTRACT', 1.0, paint), True)
        rough = g.math('ADD', 0.36, g.math('MULTIPLY', paint, 0.22), True)
        height = g.node('ShaderNodeRGBToBW')
        g.link(col, height.inputs[0])
    col = g.mix('MULTIPLY', 1.0, col, (rec.get('gain', 1.0),) * 3 + (1.0,))
    bevel = g.node('ShaderNodeBevel', samples=8)
    bevel.inputs['Radius'].default_value = 0.0016
    dot = g.node('ShaderNodeVectorMath', operation='DOT_PRODUCT')
    g.link(bevel.outputs[0], dot.inputs[0])
    g.link(geo.outputs['True Normal'], dot.inputs[1])
    edge = g.ramp(g.math('SUBTRACT', 1.0, dot.outputs['Value']), 0.015, 0.12)
    wear = g.math('MULTIPLY', edge, g.ramp(g.noise(pos, 55.0, 6.0), 0.42, 0.62), True)
    is_metal = g.ramp(metal, 0.35, 0.65)
    worn_col = g.mix('MIX', is_metal, g.mix('MULTIPLY', 1.0, col, (1.7, 1.7, 1.7, 1.0)), (0.27, 0.26, 0.25, 1.0))
    col = g.mix('MIX', g.math('MULTIPLY', wear, 0.85), col, worn_col)
    ao = g.node('ShaderNodeAmbientOcclusion', samples=8)
    ao.inputs['Distance'].default_value = 0.018
    shade = g.ramp(ao.outputs['AO'], 0.0, 1.0)
    col = g.mix('MULTIPLY', g.math('SUBTRACT', 1.0, shade, True), col, (0.55, 0.52, 0.48, 1.0))
    speck = g.ramp(g.noise(pos, 700.0, 2.0), 0.3, 0.7)
    col = g.mix('MULTIPLY', 1.0, col, _grey(g, g.math('ADD', 0.93, g.math('MULTIPLY', speck, 0.14))))
    vary = g.math('MULTIPLY', g.math('SUBTRACT', g.noise(pos, 22.0, 8.0), 0.5), 0.45)
    fine = g.math('MULTIPLY', g.math('SUBTRACT', g.noise(pos, 420.0, 3.0), 0.5), 0.16)
    rough = g.math('ADD', g.math('ADD', rough, vary), fine, True)
    mixr = g.node('ShaderNodeMix', data_type='FLOAT', clamp_factor=True)
    g.link(wear, mixr.inputs[0])
    g.link(rough, mixr.inputs[2])
    mixr.inputs[3].default_value = 0.33
    rough = g.math('MAXIMUM', mixr.outputs[0], 0.18)
    metal = g.math('MAXIMUM', metal, g.math('MULTIPLY', wear, is_metal), True)
    orm = g.node('ShaderNodeCombineColor')
    g.link(shade, orm.inputs[0])
    g.link(rough, orm.inputs[1])
    g.link(metal, orm.inputs[2])
    # Normal: the source normal, then stipple grain, then rounded edges.
    nrm = bsdf.inputs['Normal']
    bump = g.node('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.35
    bump.inputs['Distance'].default_value = 0.00025
    g.link(g.noise(pos, 1100.0, 2.0), bump.inputs['Height'])
    if nrm.is_linked:
        g.link(nrm.links[0].from_socket, bump.inputs['Normal'])
    if rec.get('by_sat'):
        emboss = g.node('ShaderNodeBump')  # engraved lines and panel edges, read from the colour map
        emboss.inputs['Strength'].default_value = 0.5
        emboss.inputs['Distance'].default_value = 0.0004
        g.link(height.outputs[0], emboss.inputs['Height'])
        g.link(emboss.outputs[0], bump.inputs['Normal'])
    round_edge = g.node('ShaderNodeBevel', samples=8)
    round_edge.inputs['Radius'].default_value = 0.0006
    g.link(bump.outputs[0], round_edge.inputs['Normal'])
    g.link(round_edge.outputs[0], nrm)
    return g, col, orm.outputs[0], bsdf.outputs[0]


def _grey(g, v):
    n = g.node('ShaderNodeCombineColor')
    for i in range(3):
        g.link(v, n.inputs[i])
    return n.outputs[0]


def bake(rec, gun, obs):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.render.bake.margin = 6
    mats = {m for o in obs for m in o.data.materials if m}
    wired = {}
    for m in mats:
        m.blend_method = 'OPAQUE'
        g, col, orm, shader = wire(rec, m)
        emit = g.node('ShaderNodeEmission')
        out = next(n for n in m.node_tree.nodes if n.type == 'OUTPUT_MATERIAL')
        target = g.node('ShaderNodeTexImage')
        wired[m] = (g, col, orm, shader, emit, out, target)
    images = {}
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    for kind, space, samples in (('baseColor', 'sRGB', 8), ('metallicRoughness', 'Non-Color', 8), ('normal', 'Non-Color', 6)):
        img = bpy.data.images.new(kind, TEX, TEX, alpha=False)
        img.colorspace_settings.name = space
        images[kind] = img
        for m, (g, col, orm, shader, emit, out, target) in wired.items():
            if kind == 'normal':
                g.link(shader, out.inputs['Surface'])
            else:
                g.link(col if kind == 'baseColor' else orm, emit.inputs['Color'])
                g.link(emit.outputs[0], out.inputs['Surface'])
            target.image = img
            m.node_tree.nodes.active = target
        scene.cycles.samples = samples
        bpy.ops.object.bake(type='NORMAL' if kind == 'normal' else 'EMIT')
        img.pack()
        print('BAKED', kind, flush=True)
    return images


def material(gun, obs, images):
    m = bpy.data.materials.new(gun)
    m.use_nodes = True
    g = Graph(m)
    bsdf = m.node_tree.nodes['Principled BSDF']
    tex = {k: g.node('ShaderNodeTexImage', image=i) for k, i in images.items()}
    g.link(tex['baseColor'].outputs[0], bsdf.inputs['Base Color'])
    sep = g.node('ShaderNodeSeparateColor')
    g.link(tex['metallicRoughness'].outputs[0], sep.inputs[0])
    g.link(sep.outputs[1], bsdf.inputs['Roughness'])
    g.link(sep.outputs[2], bsdf.inputs['Metallic'])
    nm = g.node('ShaderNodeNormalMap')
    g.link(tex['normal'].outputs[0], nm.inputs['Color'])
    g.link(nm.outputs[0], bsdf.inputs['Normal'])
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(m)
        for p in o.data.polygons:
            p.material_index = 0
        for name in [l.name for l in o.data.uv_layers if l.name != 'atlas']:
            o.data.uv_layers.remove(o.data.uv_layers[name])


def main():
    gun, src, out, only_parts = args()
    rec = RECIPES[gun]
    obs = load(rec, src)
    to_gun_frame(rec, obs)
    if only_parts:
        for o in obs:
            for faces, lo, hi in sorted(pieces(o), key=lambda p: -len(p[0])):
                if len(faces) > 12:
                    print('PIECE %s f=%d x %.3f %.3f y %.3f %.3f z %.3f %.3f' % (o.name[:24], len(faces), lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))
        return
    obs = split(rec, obs)
    for o in obs:
        if o.name in rec.get('bend', {}):
            bend(o, *rec['bend'][o.name])
        bm = bmesh.new()  # the glTF exporter drops a mesh's tangents over one face with five or more corners
        bm.from_mesh(o.data)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(o.data)
        bm.free()
    atlas(obs)
    material(gun, obs, bake(rec, gun, obs))
    root = bpy.data.objects.new(gun, None)
    bpy.context.scene.collection.objects.link(root)
    for o in obs:
        o.parent = root
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_apply=True, export_yup=True, export_texcoords=True,
                              export_normals=True, export_tangents=True, export_materials='EXPORT', export_image_format='JPEG', export_jpeg_quality=93)
    print('WROTE', out)


main()
