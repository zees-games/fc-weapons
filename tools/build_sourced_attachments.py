"""Builds the attachment GLBs that start from a licensed Sketchfab model (licence.json) plus three own-work parts.
Run: blender -b --factory-startup -P tools/build_sourced_attachments.py -- <src dir> <out dir> [<id>...]
<src dir> holds <id>/x/scene.gltf per sourced part. Written in Blender axes (+Y forward, +Z up), so the GLB faces -Z.
Origins follow the sockets: optics on their mount's underside, muzzle parts at the muzzle face, underbarrel parts
at their top, side parts on the rail face (+X out), a drum where the gun's magazine enters it."""
import bpy, bmesh, sys, os, math, tempfile
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import blender_mesh_kit as kit  # noqa: E402

MAX_TRIS = 24000
TEX = 1024


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == 'MESH']


def load(path, drop=()):
    """Imports [path] and bakes every node transform into its mesh; returns the new mesh objects."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.context.scene.objects if o not in before]
    out = []
    for o in [o for o in new if o.type == 'MESH']:
        if any(d in o.name for d in drop):
            continue
        world = o.matrix_world.copy()
        o.data = o.data.copy()
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(world)
        if world.determinant() < 0:
            o.data.flip_normals()
        out.append(o)
    for o in new:
        if o not in out:
            bpy.data.objects.remove(o)
    return out


def apply(obs, m):
    for o in obs:
        o.data.transform(m)
        o.data.update()


def yaw(obs, deg):
    apply(obs, Matrix.Rotation(math.radians(deg), 4, 'Z'))


def roll(obs, deg):
    apply(obs, Matrix.Rotation(math.radians(deg), 4, 'Y'))


def scale(obs, s):
    apply(obs, Matrix.Scale(s, 4))


def move(obs, v):
    apply(obs, Matrix.Translation(v))


def verts(obs):
    return [v.co for o in obs for v in o.data.vertices]


def bounds(obs):
    p = verts(obs)
    return Vector([min(c[i] for c in p) for i in range(3)]), Vector([max(c[i] for c in p) for i in range(3)])


def length_to(obs, axis, metres):
    lo, hi = bounds(obs)
    scale(obs, metres / (hi[axis] - lo[axis]))


def origin(obs, x='mid', y='mid', z='min'):
    lo, hi = bounds(obs)
    pick = {'min': lo, 'max': hi, 'mid': (lo + hi) / 2}
    move(obs, -Vector((pick[x].x, pick[y].y, pick[z].z)))


def cut(obs, test):
    """Removes the faces whose centre satisfies [test]."""
    for o in obs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        gone = [f for f in bm.faces if test(f.calc_center_median())]
        bmesh.ops.delete(bm, geom=gone, context='FACES')
        bm.to_mesh(o.data)
        bm.free()
    for o in [o for o in obs if not o.data.polygons]:
        obs.remove(o)
        bpy.data.objects.remove(o)


def clear_bore(obs, x, z, radius):
    """Removes every face that reaches into the tube of [radius] along the sight line, not only those centred in it:
    big cap and lens triangles are split first, so the hole stays close to round."""
    def reaches(f):
        ps = [(v.co.x - x, v.co.z - z) for v in f.verts]
        turns = []
        for i, (ax, az) in enumerate(ps):
            bx, bz = ps[(i + 1) % len(ps)]
            dx, dz = bx - ax, bz - az
            t = max(0.0, min(1.0, -(ax * dx + az * dz) / max(dx * dx + dz * dz, 1e-18)))
            if (ax + dx * t) ** 2 + (az + dz * t) ** 2 < radius * radius:
                return True
            turns.append(dx * -az - dz * -ax)
        return all(t > 1e-12 for t in turns) or all(t < -1e-12 for t in turns)
    for o in obs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        for _ in range(4):
            long = {e for f in bm.faces if reaches(f) for e in f.edges if e.calc_length() > radius * 0.3}
            if not long:
                break
            bmesh.ops.subdivide_edges(bm, edges=list(long), cuts=1, use_grid_fill=True)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if reaches(f)], context='FACES')
        bm.to_mesh(o.data)
        bm.free()
    for o in [o for o in obs if not o.data.polygons]:
        obs.remove(o)
        bpy.data.objects.remove(o)


def material(name, rgb, metallic, rough, alpha=1.0, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*rgb, 1.0)
    b.inputs['Metallic'].default_value = metallic
    b.inputs['Roughness'].default_value = rough
    if alpha < 1.0:
        b.inputs['Alpha'].default_value = alpha
        m.blend_method = 'BLEND'
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1.0)
        b.inputs['Emission Strength'].default_value = 2.0
    return m


def gunmetal():
    return material('gunmetal', (0.035, 0.037, 0.04), 0.8, 0.42)


def paint(obs, mat):
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(mat)


def mesh_object(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def discs(name, mat, places):
    """Flat round panes facing the sight line: places = [(x, y, z, radius)]."""
    bm = bmesh.new()
    for x, y, z, r in places:
        ring = [bm.verts.new((x + r * math.cos(a), y, z + r * math.sin(a))) for a in (math.tau * i / 40 for i in range(40))]
        bm.faces.new(ring)
    return mesh_object(name, bm, mat)


def glass_mat():
    return material('lens_glass', (0.08, 0.16, 0.2), 0.0, 0.05, 0.3)


def bar(name, start, end, thick, deep):
    """A gunmetal bar in the plane facing the sight line, between two (x, z) points, [deep] along the line."""
    way = Vector((end[0] - start[0], end[1] - start[1])).normalized()
    side = Vector((-way.y, way.x)) * (thick / 2)
    ring = [(start[0] + side.x, start[1] + side.y), (end[0] + side.x, end[1] + side.y), (end[0] - side.x, end[1] - side.y), (start[0] - side.x, start[1] - side.y)]
    bm = bmesh.new()
    front = [bm.verts.new((x, deep / 2, z)) for x, z in ring]
    back = [bm.verts.new((x, -deep / 2, z)) for x, z in ring]
    bm.faces.new(front)
    bm.faces.new(back[::-1])
    for i in range(4):
        bm.faces.new((front[i], back[i], back[(i + 1) % 4], front[(i + 1) % 4]))
    return mesh_object(name, bm, gunmetal())


def chevron(y, z, size):
    bm = bmesh.new()
    w, h, t = size, size * 0.8, size * 0.24
    pts = [(-w / 2, -h), (0, 0), (w / 2, -h), (w / 2 - t, -h), (0, -t * 1.4), (-w / 2 + t, -h)]
    bm.faces.new([bm.verts.new((px, y, z + pz)) for px, pz in pts])
    return mesh_object('reticle', bm, material('reticle_glass', (1.0, 0.1, 0.06), 0.0, 0.4, emit=(1.0, 0.1, 0.06)))


def end_section(obs, rear=True, depth=0.008):
    """The centre height and narrower half-width of the sight's end [depth] metres (rear = eye end)."""
    lo, hi = bounds(obs)
    edge = lo.y if rear else hi.y
    p = [c for c in verts(obs) if abs(c.y - edge) <= depth]
    x0, x1 = min(c.x for c in p), max(c.x for c in p)
    z0, z1 = min(c.z for c in p), max(c.z for c in p)
    return (z0 + z1) / 2, min(x1 - x0, z1 - z0) / 2


def sight_glass(obs, name, axis_z, radius, inset=0.004):
    lo, hi = bounds(obs)
    ends = [(y, wall_radius(obs, y, axis_z, radius)) for y in (lo.y + inset, hi.y - inset)]
    return discs(name + '_glass', glass_mat(), [(0, y, axis_z, r) for y, r in ends])


def wall_radius(obs, y, axis_z, least):
    """The radius at which a lens at [y] reaches the tube's wall (never under [least]), so it does not float."""
    trees = [BVHTree.FromPolygons([o.matrix_world @ v.co for v in o.data.vertices], [list(f.vertices) for f in o.data.polygons]) for o in obs]
    near = []
    for k in range(64):
        way = Vector((math.cos(k * math.tau / 64), 0.0, math.sin(k * math.tau / 64)))
        hits = [t.ray_cast(Vector((0.0, y, axis_z)) + way * least, way, 0.03)[3] for t in trees]
        near += [least + h for h in hits if h is not None]
    return min(min(near) + 0.0005, least * 1.45) if near else least


def bore(obs, axis_z, radius):
    """Opens a tube of [radius] along the sight line, through the model's opaque lens faces."""
    cut(obs, lambda c: c.x * c.x + (c.z - axis_z) ** 2 < radius * radius)


# ------------------------------------------------------------------ the parts
def canted_dot(src):
    obs = load(src)
    length_to(obs, 1, 0.055)
    origin(obs)
    paint(obs, gunmetal())
    lo, hi = bounds(obs)
    z = lo.z + (hi.z - lo.z) * 0.72
    y = hi.y - 0.014
    clear_bore(obs, 0.0, z, 0.0066)  # the source's own lens, painted gunmetal, shut the window
    glass = discs('canted_dot_glass', glass_mat(), [(0, y - 0.002, z, 0.0075), (0, y, z, 0.0075)])
    dot = discs('reticle', material('reticle_glass', (1.0, 0.1, 0.06), 0.0, 0.4, emit=(1.0, 0.1, 0.06)), [(0, y - 0.003, z, 0.0007)])
    return obs + [glass, dot, bar('canted_arm', (0.0, 0.001), (-0.0134, -0.0177), 0.005, 0.022), bar('canted_clamp', (-0.0094, -0.0177), (-0.0174, -0.0177), 0.008, 0.028)]


def holo_mag(src):
    obs = load(src, drop=('Glass',))
    yaw(obs, -90)
    origin(obs, y='mid', z='min')
    for o in obs:
        for v in o.data.vertices:
            v.co.z = v.co.z - 0.0095 if v.co.z >= 0.022 else v.co.z * (0.0125 / 0.022)
    lo, hi = bounds(obs)
    move(obs, (0, -0.052, 0))
    lo, hi = bounds(obs)
    holo = load(os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'attachments', 'holo.glb'))
    for o in holo:
        if o.name == 'holo_glass':
            o.name = 'holo_window'
    move(holo, (0, 0.036, 0))
    hlo, hhi = bounds(holo)
    glass = discs('holo_mag_glass', glass_mat(), [(0, lo.y + 0.004, 0.0365, 0.0115), (0, hhi.y - 0.012, 0.0365, 0.0115)])
    # The sight's pane is looked through too: one mesh with the magnifier's lenses, so it is glass and not a part in the way.
    pane = next(o for o in holo if o.name == 'holo_window')
    holo.remove(pane)
    bpy.ops.object.select_all(action='DESELECT')
    pane.select_set(True)
    glass.select_set(True)
    bpy.context.view_layer.objects.active = glass
    bpy.ops.object.join()
    return obs + holo + [glass]


def prism_4x(src):
    obs = load(src)
    yaw(obs, -90)
    origin(obs)
    z, r = end_section(obs)
    clear_bore(obs, 0.0, z, r * 0.62)
    glass = sight_glass(obs, 'prism_4x', z, r * 0.64)
    # The lenses reach the wall at the ends, wider than the tube's narrowest ring: clear what shows through them.
    clear_bore(obs, 0.0, z, max(abs(v.co.x) for v in glass.data.vertices) * 0.84)
    lo, hi = bounds(obs)
    return obs + [glass, chevron(hi.y - 0.012, z, 0.005)]


def lpvo_1_10(src):
    obs = load(src, drop=('RAIL_picattiny', 'RAIL_bolt', 'LENS'))
    yaw(obs, 180)
    length_to(obs, 1, 0.27)
    origin(obs)
    z, r = end_section(obs)
    # Some thirty materials in the source, a draw call each: only the faces that are read keep their maps.
    plain = gunmetal()
    for o in obs:
        for slot in o.material_slots:
            if not slot.material.name.startswith(('MAIN_body', 'BEZEL_top', 'BEZEL_right')):
                slot.material = plain
    return obs + [sight_glass(obs, 'lpvo_1_10', z, r * 0.72)]


def scope_7_35(src):
    obs = load(src)
    yaw(obs, 180)
    length_to(obs, 1, 0.388)
    origin(obs)
    z, r = end_section(obs)
    return obs + [sight_glass(obs, 'scope_7_35', z, r * 0.74)]


def thermal(src):
    obs = load(src, drop=('Cigarette', 'Match'))
    yaw(obs, 90)
    length_to(obs, 1, 0.32)
    origin(obs)
    z, r = end_section(obs)
    return obs + [sight_glass(obs, 'thermal', z, r * 0.72, 0.006)]


def gl_m320(src):
    obs = load(src)
    # Stand-alone furniture off: ladder sight, stock, foregrip.
    cut(obs, lambda c: c.z > 0.128 or (c.y > 0.062 and c.z > 0.04) or (c.y < -0.16 and c.z < 0.045) or c.y > 0.09)
    yaw(obs, 180)
    origin(obs, z='max')
    move(obs, (0, 0.11, 0.007))  # rear of the launcher ahead of a magazine, not through it
    return obs


def masterkey(src):
    obs = load(src, drop=('Shell_Shells',))
    length_to(obs, 1, 0.38)
    lo, hi = bounds(obs)
    top = [c.y for c in verts(obs) if c.z > hi.z - 0.005]
    move(obs, (-(lo.x + hi.x) / 2, -(min(top) + max(top)) / 2, -hi.z))
    move(obs, (0, -0.07 - bounds(obs)[0].y, 0.015))  # rear end 0.07 behind the mount
    return obs


def bipod(src):
    obs = load(src)
    for o in obs:
        if 'Leg' not in o.name and not (o.parent and 'Leg' in o.parent.name):
            continue
        s = 1.0 if sum(v.co.x for v in o.data.vertices) > 0 else -1.0
        pivot = Vector((0.012 * s, 0.0, 0.004))
        o.data.transform(Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(90), 4, 'X') @ Matrix.Rotation(math.radians(25 * s), 4, 'Y') @ Matrix.Translation(-pivot))
        if 'Spring' in o.name:  # folded, the springs lie under the legs, clear of the handguard
            o.data.transform(Matrix.Translation(pivot) @ Matrix.Scale(-1.0, 4, (0, 0, 1)) @ Matrix.Translation(-pivot))
            o.data.flip_normals()
    scale(obs, 1.2)
    move(obs, (0, 0, -0.0213 * 1.2))
    return obs


def muzzle_part(src, keep):
    obs = load(src)
    for o in [o for o in obs if o.name not in keep]:
        obs.remove(o)
        bpy.data.objects.remove(o)
    yaw(obs, -90)
    scale(obs, 0.1)
    origin(obs, y='min', z='mid')
    paint(obs, gunmetal())
    return obs


def laser_ir(src):
    obs = load(src)
    yaw(obs, 180)
    roll(obs, 90)
    origin(obs, x='min', z='mid')
    return obs


def flashlight(src):
    obs = load(src)
    yaw(obs, 90)
    roll(obs, 90)
    origin(obs, x='min', z='mid')
    return obs


def drum_mag(src):
    obs = load(src, drop=('Object_5',))
    lo, hi = bounds(obs)
    scale(obs, 0.15 / max(hi.y - lo.y, hi.x - lo.x))
    lo, hi = bounds(obs)
    # The drum body's top: the highest slice still most of the drum's thickness wide; the tower above it goes,
    # the gun's own magazine is the tower.
    wide = max(hi.x - lo.x, 0.001)
    top = lo.z
    step = (hi.z - lo.z) / 80
    for i in range(80):
        band = [c for c in verts(obs) if lo.z + i * step <= c.z < lo.z + (i + 1) * step]
        if band and max(c.x for c in band) - min(c.x for c in band) > wide * 0.75:
            top = lo.z + (i + 1) * step
    cut(obs, lambda c: c.z > top + 0.012)
    lo, hi = bounds(obs)
    body = [c for c in verts(obs) if abs(c.z - top) < 0.02]
    move(obs, (-(lo.x + hi.x) / 2, -(min(c.y for c in body) + max(c.y for c in body)) / 2, -top + 0.035))
    return obs


# own work (CC0): built from the kit's bevelled solids, in the kit's game axes (x right, y up, -z forward)
def own(name, parts):
    out = tempfile.mkdtemp(prefix='own_')
    kit.build(name, parts, out)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = load(os.path.join(out, name + '.glb'))
    mine = {'metal': gunmetal(), 'dark': material('oxide', (0.012, 0.012, 0.014), 0.6, 0.5),
            'polymer': material('polymer_black', (0.018, 0.018, 0.02), 0.0, 0.7)}
    for o in obs:
        for slot in o.material_slots:
            slot.material = mine.get(slot.material.name.split('.')[0], slot.material)
    return obs


def named(m, at, rotation=None, name='p'):
    m.xf(rotation, at)
    return (name, m)


def breacher(_src):
    r, ms = 0.0135, []
    ms.append(named(kit.chamfered_tube(0.0118, 0.0118, 0.022, 'metal', teeth=12, depth=0.05), (0, 0, -0.011), name='collar'))
    ms.append(named(kit.chamfered_ring(r, 0.04, 0.0098, 'metal'), (0, 0, -0.042), name='body'))
    for i in range(8):  # the stand-off crown's teeth
        a = math.tau * i / 8
        ms.append(named(kit.box(0.0052, 0.0042, 0.016, 'dark', bevel=0.0012), (0.0116 * math.cos(a), 0.0116 * math.sin(a), -0.068), [('z', math.degrees(a) + 90)], 'tooth%d' % i))
    for i in range(4):  # gas ports
        a = math.tau * i / 4 + math.pi / 4
        ms.append(named(kit.box(0.0065, 0.0016, 0.015, 'dark', bevel=0.0007), (r * math.cos(a), r * math.sin(a), -0.04), [('z', math.degrees(a) + 90)], 'port%d' % i))
    return own('breacher', ms)


def stubby_grip(_src):
    ms = [named(kit.box(0.024, 0.01, 0.05, 'metal', bevel=0.0016), (0, -0.005, 0), name='clamp'),
          named(kit.screw((0.012, -0.005, 0.0), (1, 0, 0), 0.0032), (0, 0, 0), name='bolt')]
    down = [('x', 90)]
    ms.append(named(kit.chamfered_tube(0.0145, 0.0145, 0.012, 'polymer'), (0, -0.015, 0), down, 'neck'))
    ms.append(named(kit.chamfered_tube(0.0155, 0.0165, 0.034, 'polymer'), (0, -0.037, 0), down, 'body'))
    for i in range(4):
        ms.append(named(kit.chamfered_ring(0.0174, 0.003, 0.014, 'dark', c=0.0008), (0, -0.025 - i * 0.0075, 0), down, 'rib%d' % i))
    ms.append(named(kit.chamfered_tube(0.0175, 0.0175, 0.006, 'dark'), (0, -0.057, 0), down, 'cap'))
    return own('stubby_grip', ms)


def fast_mag(_src):
    # A floorplate sleeve with a webbing pull loop; sized like the extended magazine (0.030 x 0.034), so it scales with each gun's.
    ms = [named(kit.box(0.0318, 0.02, 0.0356, 'polymer', bevel=0.003), (0, 0.008, 0), name='sleeve'),
          named(kit.box(0.034, 0.005, 0.038, 'dark', bevel=0.0018), (0, -0.004, 0), name='floor')]
    for i in range(3):
        ms.append(named(kit.box(0.0328, 0.0016, 0.0366, 'dark', bevel=0.0005), (0, 0.004 + i * 0.0045, 0), name='rib%d' % i))
    for side in (-1, 1):
        ms.append(named(kit.box(0.012, 0.022, 0.0024, 'dark', bevel=0.0008), (0, -0.017, side * 0.0075), [('x', side * 14)], 'strap%d' % side))
    ms.append(named(kit.box(0.012, 0.0026, 0.011, 'dark', bevel=0.001), (0, -0.0285, 0), name='bight'))
    return own('fast_mag', ms)


def barrel_sleeve(name, radius, teeth=0, depth=0.0):
    """A barrel profile over a gun's own, rear at the origin: made for a 0.010 m barrel radius and a 0.2 m bare length, both scaled
    per gun (AwAttachmentSockets.barrel_scale)."""
    ms = [named(kit.chamfered_tube(radius * 1.12, radius * 1.12, 0.022, 'metal', c=0.0016, segs=96), (0, 0, -0.009), name='shoulder'),
          named(kit.chamfered_tube(radius * 1.12, radius, 0.008, 'metal', c=0.0004, segs=96), (0, 0, -0.0235), name='step'),
          named(kit.chamfered_tube(radius, radius, 0.158, 'metal', c=0.0012, segs=192 if teeth else 96, teeth=teeth, depth=depth), (0, 0, -0.105), name='profile'),
          named(kit.chamfered_tube(radius, radius * 0.94, 0.018, 'metal', c=0.0018, segs=96), (0, 0, -0.191), name='crown')]
    return own(name, ms)


def barrel_suppressed(_src):
    # A full-length can from the handguard over the muzzle; true width (scaled only for a barrel too thick for it), 0.2 m long before scaling.
    r = 0.0185
    ms = [named(kit.chamfered_tube(r * 1.05, r * 1.05, 0.016, 'dark', c=0.0014, segs=160, teeth=40, depth=0.05), (0, 0, -0.007), name='collar'),
          named(kit.chamfered_ring(r, 0.176, 0.0075, 'metal', c=0.0016, segs=96), (0, 0, -0.102), name='can'),
          named(kit.chamfered_ring(r * 0.965, 0.011, 0.0062, 'dark', c=0.0022, segs=96), (0, 0, -0.1945), name='cap'),
          named(kit.chamfered_tube(0.0066, 0.0066, 0.003, 'dark', segs=48), (0, 0, -0.193), name='bore')]
    for i, z in enumerate((-0.022, -0.072, -0.122, -0.172)):
        ms.append(named(kit.chamfered_ring(r * 1.028, 0.0035, r * 0.94, 'dark', c=0.0006, segs=96), (0, 0, z), name='band%d' % i))
    for i in range(6):  # the end cap's wrench notches
        a = math.tau * i / 6
        ms.append(named(kit.box(0.0034, 0.005, 0.0026, 'metal', bevel=0.0005), (0.0135 * math.cos(a), 0.0135 * math.sin(a), -0.1995), [('z', math.degrees(a) + 90)], 'notch%d' % i))
    return own('barrel_suppressed', ms)


def grip_stippled(_src):
    """A rubber sleeve round a pistol grip, its faces covered in raised dots: 0.030 wide, 0.048 deep, 0.045 tall, scaled per gun
    (AwAttachmentSockets.grip_scale)."""
    wide, deep, tall, cols, rows = 0.030, 0.048, 0.045, 132, 46
    m = kit.Mesh('dark')
    verts, faces = [], []

    def ring(grow, y, dots):
        for i in range(cols):
            a = math.tau * i / cols
            c, s = math.cos(a), math.sin(a)
            x = math.copysign(abs(c) ** (2 / 2.7), c) * (wide / 2 + grow)
            z = math.copysign(abs(s) ** (2 / 2.7), s) * (deep / 2 + grow)
            lift = 0.0006 if dots is not None and (i + dots) % 2 == 0 else 0.0
            verts.append((x + c * lift, y, z + s * lift))
    ring(-0.002, tall / 2, None)
    ring(0.0002, tall / 2, None)
    ring(0.0012, tall / 2 - 0.0012, None)
    for k in range(rows):  # a smooth band at both ends, dots between
        y = tall / 2 - 0.003 - (tall - 0.006) * k / (rows - 1)
        ring(0.0012, y, k // 1 if 1 < k < rows - 2 and k % 2 == 0 else None)
    ring(0.0012, -tall / 2 + 0.0012, None)
    ring(0.0002, -tall / 2, None)
    ring(-0.002, -tall / 2, None)
    for k in range(rows + 5):
        for i in range(cols):
            i2 = (i + 1) % cols
            faces.append((k * cols + i, k * cols + i2, (k + 1) * cols + i2, (k + 1) * cols + i))
    m.add(verts, faces)
    return own('grip_stippled', [named(m, (0, 0, 0), name='sleeve')])


def plate(outline, wide, mat, bevel=0.002):
    """A flat piece cut to a side outline of (z, y) points, wide along X, its edges rounded."""
    b = bmesh.new()
    left = [b.verts.new((-wide / 2, y, z)) for z, y in outline]
    right = [b.verts.new((wide / 2, y, z)) for z, y in outline]
    b.faces.new(left)
    b.faces.new(right[::-1])
    for i in range(len(outline)):
        k = (i + 1) % len(outline)
        b.faces.new((left[k], left[i], right[i], right[k]))
    bmesh.ops.recalc_face_normals(b, faces=list(b.faces))
    bmesh.ops.bevel(b, geom=list(b.edges), offset=bevel, offset_type='OFFSET', segments=3, profile=0.5, affect='EDGES')
    b.verts.ensure_lookup_table()
    m = kit.Mesh(mat).add([tuple(v.co) for v in b.verts], [tuple(v.index for v in f.verts) for f in b.faces])
    b.free()
    return m


def rod(a, b, r, mat):
    """A round rod from a to b, both (z, y)."""
    dz, dy = b[0] - a[0], b[1] - a[1]
    return named(kit.chamfered_tube(r, r, math.hypot(dz, dy), mat, c=0.0008, segs=40), (0, (a[1] + b[1]) / 2, (a[0] + b[0]) / 2), [('x', -math.degrees(math.atan2(dy, dz)))], 'bar%.3f%.3f' % a)


def butt_pad(z, y, tall, wide):
    """A ribbed rubber pad, its front face at z."""
    ms = [named(kit.box(wide, tall, 0.012, 'dark', bevel=0.004), (0, y, z + 0.006), name='pad')]
    for i in range(9):
        ms.append(named(kit.box(wide * 0.86, 0.0045, 0.0022, 'dark', bevel=0.0008), (0, y + tall * (i - 4) / 10.5, z + 0.0125), name='rib%d' % i))
    return ms


# The stocks start at the cut a gun's own stock leaves (tools/split_part.py), made for a cut 0.036 m wide and 0.045 m tall and
# scaled across per gun (AwAttachmentSockets.stock_scale). Rear is +Z.
def stock_mount(deep):
    return [named(kit.box(0.0375, 0.0465, deep, 'metal', bevel=0.0022), (0, 0, deep / 2 - 0.001), name='mount'),
            named(kit.screw((0.0188, 0.012, deep / 2), (1, 0, 0), 0.0028), (0, 0, 0), name='screw1'), named(kit.screw((0.0188, -0.012, deep / 2), (1, 0, 0), 0.0028), (0, 0, 0), name='screw2')]


def stock_none(_src):
    ms = stock_mount(0.009)
    ms.append(named(kit.chamfered_tube(0.0125, 0.0125, 0.006, 'dark', c=0.0016, segs=64, teeth=24, depth=0.05), (0, 0.003, 0.010), name='boss'))
    ms.append(named(kit.chamfered_ring(0.009, 0.0032, 0.0056, 'nickel', c=0.0008, segs=48), (0, -0.011, 0.013), [('y', 90)], 'sling_loop'))
    return own('stock_none', ms)


def stock_skeleton(_src):
    ms = stock_mount(0.014) + [
        rod((0.010, 0.010), (0.192, 0.010), 0.0085, 'metal'), rod((0.010, -0.012), (0.190, -0.083), 0.0062, 'metal'),
        rod((0.118, 0.008), (0.118, -0.053), 0.0048, 'metal'),
        named(kit.chamfered_tube(0.0125, 0.0125, 0.085, 'polymer', c=0.002, segs=64), (0, 0.010, 0.098), name='cheek_sleeve'),
        named(plate([(0.184, 0.026), (0.197, 0.026), (0.197, -0.098), (0.187, -0.098), (0.180, -0.078), (0.180, -0.004)], 0.026, 'metal'), (0, 0, 0), name='butt')]
    return own('stock_skeleton', ms + butt_pad(0.196, -0.036, 0.126, 0.030))


def stock_precision(_src):
    ms = stock_mount(0.016) + [
        named(plate([(0.010, 0.017), (0.176, 0.017), (0.176, -0.090), (0.150, -0.096), (0.128, -0.088), (0.112, -0.052), (0.078, -0.034), (0.010, -0.021)], 0.026, 'polymer', 0.003), (0, 0, 0), name='body'),
        named(plate([(0.052, 0.010), (0.112, 0.010), (0.112, -0.016), (0.068, -0.016)], 0.0285, 'metal', 0.0014), (0, 0, 0), name='side_plate'),
        named(plate([(0.038, 0.026), (0.046, 0.034), (0.156, 0.034), (0.164, 0.026), (0.164, 0.019), (0.038, 0.019)], 0.033, 'dark', 0.004), (0, 0, 0), name='cheek_rest'),
        named(kit.chamfered_tube(0.0105, 0.0105, 0.031, 'metal', c=0.001, segs=96, teeth=28, depth=0.06), (0, 0.000, 0.140), [('y', 90)], 'cheek_wheel'),
        named(plate([(0.187, 0.030), (0.198, 0.030), (0.198, -0.100), (0.187, -0.100)], 0.029, 'metal'), (0, 0, 0), name='butt')]
    for z in (0.062, 0.140):
        ms.append(named(kit.chamfered_tube(0.0042, 0.0042, 0.014, 'nickel', c=0.0006, segs=32), (0, 0.017, z), [('x', 90)], 'post%.2f' % z))
    for y in (0.006, -0.066):
        ms.append(rod((0.170, y), (0.190, y), 0.0052, 'nickel'))
    ms += [named(kit.screw((0.0143, 0.003, 0.064), (1, 0, 0), 0.0024), (0, 0, 0), name='screw3'), named(kit.screw((0.0143, 0.003, 0.104), (1, 0, 0), 0.0024), (0, 0, 0), name='screw4')]
    return own('stock_precision', ms + butt_pad(0.197, -0.035, 0.132, 0.032))


def stock_retractable(_src):
    """The sliding stock of a roller-delayed SMG, pulled out: two flat rails beside the receiver, an end cap, a curved butt. Joined into mp5a5.glb by tools/join_part.py."""
    ms = [named(kit.box(0.0405, 0.060, 0.024, 'metal', bevel=0.003), (0, 0.004, 0.011), name='cap'),
          named(kit.chamfered_tube(0.0105, 0.0105, 0.006, 'dark', c=0.0014, segs=64, teeth=20, depth=0.05), (0, 0.004, 0.024), name='cap_boss'),
          named(kit.box(0.014, 0.009, 0.013, 'dark', bevel=0.0018), (0, -0.0285, 0.012), name='release_lever')]
    for side in (-1, 1):
        ms.append(named(kit.box(0.0052, 0.0125, 0.262, 'metal', bevel=0.0014), (side * 0.0232, 0.004, 0.081), name='rail%d' % side))
        ms.append(named(kit.box(0.0030, 0.0190, 0.020, 'metal', bevel=0.0010), (side * 0.0212, 0.004, 0.012), name='guide%d' % side))
        for i in range(4):
            ms.append(named(kit.box(0.0056, 0.0055, 0.0065, 'dark', bevel=0.0010), (side * 0.0233, -0.0012, 0.050 + 0.034 * i), name='notch%d%d' % (side, i)))
        ms.append(named(kit.screw((side * 0.0252, 0.004, 0.203), (side, 0, 0), 0.0030), (0, 0, 0), name='butt_screw%d' % side))
    ms.append(named(plate([(0.190, 0.024), (0.206, 0.040), (0.214, 0.040), (0.209, 0.010), (0.208, -0.030), (0.214, -0.078), (0.222, -0.092), (0.212, -0.092), (0.199, -0.074), (0.194, -0.036), (0.192, -0.012)], 0.0515, 'metal', 0.0026), (0, 0, 0), name='butt'))
    for i in range(11):
        y = 0.026 - 0.0095 * i
        z = 0.2093 + 0.0042 * ((y + 0.026) / 0.052) ** 2
        ms.append(named(kit.box(0.043, 0.0040, 0.0036, 'dark', bevel=0.0010), (0, y, z), name='butt_rib%d' % i))
    return own('stock_retractable', ms)


PARTS = {
    'canted_dot': canted_dot, 'holo_mag': holo_mag, 'prism_4x': prism_4x, 'lpvo_1_10': lpvo_1_10,
    'scope_7_35': scope_7_35, 'thermal': thermal, 'gl_m320': gl_m320, 'masterkey': masterkey, 'bipod': bipod,
    'muzzle_brake': lambda src: muzzle_part(os.path.join(os.path.dirname(src), 'scene.gltf'), ('Object_6', 'Object_7')),
    'flash_hider': lambda src: muzzle_part(src.replace('flash_hider', 'muzzle_brake'), ('Object_11',)),
    'laser_ir': laser_ir, 'flashlight': flashlight, 'drum_mag': drum_mag,
    'breacher': breacher, 'stubby_grip': stubby_grip, 'fast_mag': fast_mag,
    'barrel_heavy': lambda _src: barrel_sleeve('barrel_heavy', 0.0142), 'barrel_fluted': lambda _src: barrel_sleeve('barrel_fluted', 0.0136, 8, 0.2),
    'barrel_suppressed': barrel_suppressed, 'grip_stippled': grip_stippled,
    'stock_none': stock_none, 'stock_skeleton': stock_skeleton, 'stock_precision': stock_precision, 'stock_retractable': stock_retractable,
}


def finish(obs):
    total = sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
    if total > MAX_TRIS:
        for o in obs:
            if len(o.data.polygons) < 500:
                continue
            bpy.context.view_layer.objects.active = o
            mod = o.modifiers.new('d', 'DECIMATE')
            mod.ratio = MAX_TRIS / total
            bpy.ops.object.modifier_apply(modifier=mod.name)
    for img in bpy.data.images:
        w, h = img.size
        if max(w, h) > TEX:
            k = TEX / max(w, h)
            img.scale(max(1, int(w * k)), max(1, int(h * k)))
            img.pack()
    return sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    src_dir, out_dir, only = args[0], args[1], args[2:]
    os.makedirs(out_dir, exist_ok=True)
    for name, fn in PARTS.items():
        if only and name not in only:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        obs = fn(os.path.join(src_dir, name, 'x', 'scene.gltf'))
        for o in list(bpy.context.scene.objects):
            if o not in obs:
                bpy.data.objects.remove(o)
        tris = finish(obs)
        lo, hi = bounds(obs)
        print('BUILT %s tris=%d x %.3f..%.3f y %.3f..%.3f z %.3f..%.3f (blender)' % (name, tris, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))
        bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, name + '.glb'), export_format='GLB', export_image_format='JPEG', export_jpeg_quality=90, export_animations=False)


main()
