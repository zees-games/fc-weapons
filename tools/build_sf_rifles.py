"""Builds the shipped GLB of a rifle from a textured high-poly CC-BY source (credited in CREDITS.md, licence.json and
AwWeaponArt.CREDITS). The source's own PBR textures are kept, scaled to TEX px and written JPEG (the web download):
  blender -b -P tools/build_sf_rifles.py -- <recipe> <source scene.gltf> <out .glb> [tex px]
Recipes below give the source frame: which axis the muzzle points along, the grip point that becomes the origin, the overall
length in metres, and which source meshes make each node (unlisted meshes go to `body`, `drop` is left out). A source that
welds parts into one mesh lists it in `loose`: it is cut into its loose pieces, and a piece wholly inside a `boxes` box (source
units, min and max corners) goes to that box's node, or is left out when the node is `drop`.
Nodes, origins all at the model origin: body, magazine (the row's `mag_node`), bolt (the row's `bolt_node`), and any other
box's node (static, like body).
Frame written: muzzle -Z, up +Y, origin at the top of the pistol grip, the same as every other model in the pack."""
import bpy, sys, math
from mathutils import Matrix, Vector

RECIPES = {
	# Howa Type 89 by 8sianDude (CC-BY-4.0). Source: Z up, muzzle -Y, 7.58 units long; 0.916 m real.
	'burst_rifle': {'length': 0.916, 'muzzle': '-Y', 'grip': (0.0, 0.80, 0.85),
		'parts': {'magazine': ('20rnd_mag', 'mag_follower'), 'bolt': ('bolt_type89',)},
		'drop': ('bipod', 'bullets', 'bullet_chamber'),
		# The source stock carries a decal sticker baked into its base colour: painted out (saturation > 0.15, plus the light
		# pixels > 0.35 around it, grown 24 px).
		'paint_out': {'type89_lower_bipod_baseColor': (0.15, 0.35, 24)}},
	# G3 by Ulrik Langvandsbraten (CC-BY-4.0). Source: Z up, muzzle +Y, about 121 units long; 1.025 m real. The scope, the
	# suppressor (with its bipod), the smoke plane and the spare mesh copies laid out beside the gun are left out.
	'battle_rifle': {'length': 1.025, 'muzzle': '+Y', 'grip': (-2.8, -20.0, 0.0),
		'drop': ('Scope001', 'Silencer001', 'Plane006', 'MainBody003', 'Grip002'),
		'loose': ('MainBody001',),
		'boxes': {'magazine': ((-4.5, -5.6, -15.3), (-1.0, 4.0, 3.9)), 'drop': ((5.0, -100.0, -100.0), (100.0, 100.0, 100.0))}},
	# Sci-fi energy rifle by Fainclaw (CC-BY-4.0), the charge_rifle. Source: Z up, muzzle -Y, 0.84 units long; 0.9 m here. No
	# magazine (the cell reload brings its own), so every mesh, the optic glass too, is the body.
	'energy_rifle': {'length': 0.9, 'muzzle': '-Y', 'grip': (0.0, 0.1066, -0.045), 'drop': ()},
	# MP5 by Rotuma (CC-BY-4.0). Source: Z up, muzzle -Y, 0.652 units long; 0.68 m real (fixed stock). The magazine has its own
	# material and mesh; the bolt is the piece seen through the ejection port.
	'smg': {'length': 0.68, 'muzzle': '-Y', 'grip': (0.0, 0.045, 0.0),
		'parts': {'magazine': ('Mag_low',), 'bolt': ('Bolt_low',)}, 'drop': ()},
	# M4 by SpatialNeglect (CC-BY-4.0). Source: Z up, muzzle -Y, 0.667 units; 0.76 m real (stock half out). The red dot and
	# the sling are left out (the pack seats iron sights on the rail and the gas block).
	'carbine': {'length': 0.76, 'muzzle': '-Y', 'grip': (0.0, 0.075, -0.045),
		'parts': {'magazine': ('Magazine_m4',), 'bolt': ('BoltCarrier_m4',)}, 'drop': ('Scope_scope', 'Sling_sling')},
	# Double derringer by Alexandar Dushkov (CC-BY-4.0). Source: Z up, muzzle -X, 0.917 units; 0.124 m real. One body node:
	# the reload breaks the barrels open by the view runtime's launcher style.
	'derringer': {'length': 0.124, 'muzzle': '-X', 'grip': (0.2, 0.0, 0.1), 'drop': ()},
	# M60 by Matej Ondra (CC-BY-4.0), the lmg. Source: Z up, muzzle -Y, 1.108 units; 1.105 m real. Its nodes carry a yaw and pitch
	# tilt: `level` names the node whose rotation is taken out first (the grip point is in that levelled frame). The deployed
	# bipod legs are left out; the top cover, the belt rounds in the tray and the carry handle stay on the body (the belt reload
	# places its hands by the view runtime's numbers, not by model nodes).
	'lmg': {'length': 1.105, 'muzzle': '-Y', 'grip': (0.0, 0.41, 0.31), 'level': 'gee_low2', 'drop': ('BiL_low2', 'BiLegA_low2')},
	# Remington 870 by a Sketchfab artist (CC-BY-4.0; see CREDITS.md). Source: Z up, muzzle +Y, 9.75 units; 1.06 m real. One merged mesh:
	# split into loose pieces, the pump forend (y 1.38 to 3.42) is the slide. The two loose shell meshes are left out.
	'pump_shotgun': {'length': 1.06, 'muzzle': '+Y', 'grip': (0.0, -1.6, 0.1), 'drop': ('Object_2', 'Object_3'),
		'loose': ('Object_4',), 'boxes': {'shotgunpomp': ((-0.3, 1.38, 0.0), (0.3, 3.42, 0.6))}},
	# FN SPR A3G by 8sianDude (CC-BY-4.0). Source: Z up, muzzle +Y, 9.57 units; 1.14 m real. The scope stays on the body (its own
	# glass and rings). The spare magazine, the rounds and the display plate are left out; the bolt handle and the bolt body are the
	# 'bolt' part (the loose island boxes below). The trigger lies inside the bolt box, so its own box comes first: cut into the
	# bolt it swung out with the lifted handle (owner footage 2026-12-17).
	'marksman': {'length': 1.14, 'muzzle': '+Y', 'grip': (0.0, -2.3, 0.8), 'drop': ('Object_5',), 'loose': ('Object_6',),
		'boxes': {'trigger': ((-0.09, -1.72, 0.45), (0.09, -1.41, 0.76)), 'bolt': ((-0.05, -1.7, 0.5), (0.6, -1.3, 1.25)),
			'drop': ((-1.0, -10.0, -1.0), (1.0, 10.0, 0.25))}},
	# M-134 minigun by Nik Vega (CC-BY-4.0). Source: skinned, Z up, muzzle -Y, 0.94 m. Armature applied; the bone-shape sphere is left out.
	'minigun': {'length': 0.94, 'muzzle': '-Y', 'grip': (0.0, 0.115, 0.237), 'drop': ('Icosphere',)},
	# Monster Hunter's .666 revolver by Mateusz Wolinski (CC-BY-4.0). Source: Z up, muzzle -X, 1005 units; 0.32 m real. The rosary
	# beads hanging from the grip are left out; the drum is the `cylinder` part, the hammer the `bolt`.
	'revolver': {'length': 0.32, 'muzzle': '-X', 'grip': (318.0, 0.0, -50.0), 'parts': {'cylinder': ('drum',), 'bolt': ('cock',)},
		'drop': ('rosary', 'Sphere.018', 'Plane')},
	# Bullpup assault rifle by hunter26 (CC-BY-4.0). Source tiny, long axis Y; 0.75 m real. tools/split_bullpup_mag.py then makes
	# its magazine the `magazine` node.
	'bullpup': {'length': 0.75, 'muzzle': '-Y', 'grip': (0.006, 0.001, 0.0188), 'drop': ()},
	# Minebea PM-9 by 8sianDude (CC-BY-4.0). Source long axis Y; spare magazines and loose rounds laid out beside it are left out.
	'machine_pistol': {'length': 0.42, 'muzzle': '-Y', 'grip': (0.258, 3.80, 0.893),
		'drop': ('minebea_pm_9.001', 'minebea_pm_9.002', 'minebea_pm_9.003')},
	# AA-12 Redesign by Naudaff3D (CC-BY-4.0), the drum_shotgun. Source: Z up, muzzle +X, 14.98 units; 0.99 m real. No texture images
	# (flat PBR material factors); tools/finish_drum_shotgun.py then gives it the procedural PBR finish (steel, receiver, polymer, rail). The red dot and scope are left out (the pack seats its own sights); the drum is `drum_magazine`.
	'drum_shotgun': {'length': 0.99, 'muzzle': '+X', 'grip': (-2.3, 0.0, 2.3),
		'parts': {'drum_magazine': ('Object_15', 'Object_16')},
		'drop': ('Object_25', 'Object_26', 'Object_27', 'Object_28', 'Object_29')},
	# Plasma Rifle by Manny Ruiz (CC-BY-4.0), the beamer. Source: one 35k-tri mesh with its own PBR maps, Z up, muzzle +Y, 3.4 units;
	# 0.95 m here (the muzzle is -Y: the vent block, the front post and the foregrip; the grip is the curved handle behind them).
	# The 4-tri sight card is left out.
	'plasma_rifle': {'length': 0.95, 'muzzle': '-Y', 'grip': (0.225, 0.488, 0.466), 'drop': ('Object017',)},
	# RPG-7 by paolinorenzo (CC-BY-4.0), the launcher. Source: 15 meshes with one PBR set, Z up, muzzle -X, 2.07 units with the
	# warhead; the warhead (Ojiva) is left out because the game's rocket round is loaded at the breech; 1.1 m here.
	'rocket_launcher': {'length': 1.1, 'muzzle': '-X', 'grip': (-0.26, 0.0, -0.12), 'drop': ('Ojiva',)},
}

args = sys.argv[sys.argv.index('--') + 1:]
R = RECIPES[args[0]]
SRC, OUT = args[1], args[2]
TEX = int(args[3]) if len(args) > 3 else 2048

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
for o in [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith(R.get('loose', ()))]:
	bpy.ops.object.select_all(action='DESELECT')
	o.select_set(True)
	bpy.context.view_layer.objects.active = o
	bpy.ops.object.mode_set(mode='EDIT')
	bpy.ops.mesh.select_all(action='SELECT')
	bpy.ops.mesh.separate(type='LOOSE')
	bpy.ops.object.mode_set(mode='OBJECT')
# A skinned source (the minigun) is baked in its rest pose: the evaluated mesh replaces the armature-driven one.
_dg = bpy.context.evaluated_depsgraph_get()
for o in [o for o in bpy.data.objects if o.type == 'MESH' and any(m.type == 'ARMATURE' for m in o.modifiers)]:
	o.data = bpy.data.meshes.new_from_object(o.evaluated_get(_dg))
	o.modifiers.clear()
meshes = [o for o in bpy.data.objects if o.type == 'MESH']
LEVEL = Matrix.Identity(4)
if 'level' in R:
	ref = next(o for o in meshes if o.name.startswith(R['level']))
	LEVEL = ref.matrix_world.to_quaternion().to_matrix().to_4x4().inverted()
lo = [min((o.matrix_world @ v.co)[i] for o in meshes for v in o.data.vertices) for i in range(3)]
hi = [max((o.matrix_world @ v.co)[i] for o in meshes for v in o.data.vertices) for i in range(3)]


def inside(o, box):
	return all(box[0][i] <= (o.matrix_world @ v.co)[i] <= box[1][i] for v in o.data.vertices for i in range(3))


def part_of(o):
	name = o.name
	if any(name.startswith(d) for d in R['drop']):
		return None
	if name.startswith(R.get('loose', ())):
		for part, box in R.get('boxes', {}).items():
			if inside(o, box):
				return None if part == 'drop' else part
	for part, prefixes in R.get('parts', {}).items():
		if any(name.startswith(p) for p in prefixes):
			return part
	return 'body'


# Muzzle to Blender +Y (glTF -Z after the Y-up export), grip to the origin, scaled to the real length.
axis = R['muzzle']
turn = {'-Y': Matrix.Rotation(math.pi, 4, 'Z'), '+Y': Matrix.Identity(4), '-X': Matrix.Rotation(-math.pi / 2, 4, 'Z'),
	'+X': Matrix.Rotation(math.pi / 2, 4, 'Z')}[axis]
keep = [o for o in meshes if part_of(o) is not None]
ax = 1 if axis.endswith('Y') else 0
span = max((LEVEL @ o.matrix_world @ v.co)[ax] for o in keep for v in o.data.vertices) - min((LEVEL @ o.matrix_world @ v.co)[ax] for o in keep for v in o.data.vertices)
S = R['length'] / span
TO_GUN = Matrix.Scale(S, 4) @ turn @ Matrix.Translation(-Vector(R['grip'])) @ LEVEL

groups = {}
for o in meshes:
	part = part_of(o)
	if part is None:
		bpy.data.objects.remove(o, do_unlink=True)
		continue
	o.data = o.data.copy()
	o.data.transform(TO_GUN @ o.matrix_world)
	o.parent = None
	o.matrix_world = Matrix.Identity(4)
	groups.setdefault(part, []).append(o)
for o in [o for o in bpy.data.objects if o.type != 'MESH']:
	bpy.data.objects.remove(o, do_unlink=True)

root = bpy.data.objects.new(args[0], None)
bpy.context.scene.collection.objects.link(root)
for part, objs in sorted(groups.items()):
	bpy.ops.object.select_all(action='DESELECT')
	for o in objs:
		o.select_set(True)
	bpy.context.view_layer.objects.active = objs[0]
	if len(objs) > 1:
		bpy.ops.object.join()
	ob = bpy.context.view_layer.objects.active
	ob.name = ob.data.name = part
	ob.parent = root
	vs = [v.co for v in ob.data.vertices]
	print('NODE', part, 'tris', sum(len(p.vertices) - 2 for p in ob.data.polygons),
		'bounds', [round(min(v[i] for v in vs), 3) for i in range(3)], [round(max(v[i] for v in vs), 3) for i in range(3)])

def paint_out(img, sat_min, light_min, grow):
	"""Fills the saturated (decal) pixels and the light ones inside their box, grown by `grow` px, with the median colour of the
	plain pixels around them."""
	import numpy as np
	w, h = img.size
	a = np.empty(w * h * 4, np.float32)
	img.pixels.foreach_get(a)
	a = a.reshape(h, w, 4)
	m = (a[:, :, :3].max(2) - a[:, :, :3].min(2)) > sat_min
	ys, xs = np.nonzero(m)
	if len(ys):
		box = (slice(max(0, ys.min() - grow), ys.max() + grow + 1), slice(max(0, xs.min() - grow), xs.max() + grow + 1))
		m[box] |= a[box][:, :, :3].max(2) > light_min
	for _ in range(grow):
		g = m.copy()
		g[1:] |= m[:-1]; g[:-1] |= m[1:]; g[:, 1:] |= m[:, :-1]; g[:, :-1] |= m[:, 1:]
		m = g
	ys, xs = np.nonzero(m)
	if not len(ys):
		return
	box = (slice(ys.min(), ys.max() + 1), slice(xs.min(), xs.max() + 1))
	plain = a[box][~m[box]]
	a[m] = np.median(plain, axis=0) if len(plain) else a[~m].mean(0)
	img.pixels.foreach_set(a.ravel())
	img.update()
	print('PAINTED', img.name, int(m.sum()), 'px')


for img in bpy.data.images:
	for name, spec in R.get('paint_out', {}).items():
		if img.name.startswith(name):
			paint_out(img, *spec)
	if img.size[0] > TEX or img.size[1] > TEX:
		f = TEX / max(img.size[0], img.size[1])
		img.scale(max(1, int(img.size[0] * f)), max(1, int(img.size[1] * f)))
	print('IMAGE', img.name, tuple(img.size))
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_apply=True, export_yup=True, export_texcoords=True,
	export_normals=True, export_materials='EXPORT', export_image_format='JPEG', export_jpeg_quality=92)
print('SCALE', round(S, 5), 'WROTE', OUT)
