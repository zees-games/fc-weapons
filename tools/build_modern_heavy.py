"""Builds the shipped GLB of a modern heavy weapon (machine guns, anti-materiel and precision rifles, shotguns, service pistol)
from a textured CC-BY source (credited in CREDITS.md, licence.json and AwWeaponArt.CREDITS):
  blender -b -P tools/build_modern_heavy.py -- <recipe> <source scene.gltf> <out .glb> [tex px]
A recipe gives the source frame (Blender, after import): the axis the muzzle points along, the grip point that becomes the
origin, the real length in metres and whether the source is drawn left-handed (`mirror`). `boxes` cuts the welded meshes into
their loose pieces; a piece wholly inside a box (source units) goes to that node, or is left out when the node is `drop`.
The first box that holds a piece wins. `parts` gives a whole mesh, by name prefix, to a node. The rest is `body`.
A mirrored source has its geometry flipped, its u coordinate and textures flipped with it (every shell keeps its winding, so
later skins read the right way round) and the normal map's X negated.
Frame written: muzzle -Z, up +Y, origin at the top of the pistol grip."""
import bpy, bmesh, sys, math
from mathutils import Matrix, Vector

RECIPES = {
	# M249 by ArtDmitriyK (CC-BY-4.0). One merged mesh, muzzle -Y, 1.217 units; 1.04 m real. The source has its charging handle
	# on the left: mirrored. The scope and its mount are left out (optics are mounts). `cover` is the feed cover with its rail,
	# `magazine` the belt box, `bolt` the charging handle, `bipod` the legs (the carry folds them while sprinting).
	'm249': {'length': 1.04, 'muzzle': '-Y', 'grip': (0.0, 0.215, 0.03), 'mirror': True, 'boxes': [
		('drop', (-0.031, 0.05, 0.2), (0.031, 0.25, 0.31)),
		('drop', (-0.031, 0.05, 0.235), (0.031, 0.33, 0.31)),
		('magazine', (-0.07, -0.01, -0.045), (0.07, 0.09, 0.078)),
		('trigger', (-0.0065, 0.12, -0.004), (0.0065, 0.18, 0.043)),
		('bolt', (0.015, 0.105, 0.115), (0.082, 0.25, 0.158)),
		('cover', (-0.05, -0.03, 0.149), (0.05, 0.365, 0.216)),
		('bipod', (-0.262, -0.425, -0.31), (0.262, -0.365, 0.04)),
	]},
	# PKP Pecheneg by chipmunkman (CC-BY-4.0). Muzzle -Y, 21.72 units; 1.16 m real. Right-handed already. The source's scope
	# (polySurface38) is left out; its other meshes are the belt box, the charging handle, the trigger and the bipod.
	'pkp': {'length': 1.16, 'muzzle': '-Y', 'grip': (0.0, 4.4, 2.95), 'parts': {
		'drop': ['polySurface38'], 'magazine': ['polySurface16'], 'bolt': ['polySurface32'], 'trigger': ['polySurface30'],
		'bipod': ['polySurface40'],
	}, 'boxes': [
		('cover', (-1.15, -0.6, 4.0), (0.62, 5.45, 5.2)),
	]},
}

args = sys.argv[sys.argv.index('--') + 1:]
R = RECIPES[args[0]]
SRC, OUT = args[1], args[2]
TEX = int(args[3]) if len(args) > 3 else 4096

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
dg = bpy.context.evaluated_depsgraph_get()
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
# The hierarchy and any skin baked into plain meshes in source space.
for o in meshes:
	me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
	world = o.matrix_world.copy()
	o.modifiers.clear()
	o.data = me
	o.parent = None
	o.matrix_world = Matrix.Identity(4)
	me.transform(world)
	if world.determinant() < 0:
		me.flip_normals()


def islands(me, eps):
	"""Face indices of each loose piece, vertices closer than `eps` counted as one."""
	root = list(range(len(me.vertices)))

	def find(i):
		while root[i] != i:
			root[i] = root[root[i]]
			i = root[i]
		return i

	cells = {}
	for v in me.vertices:
		key = tuple(round(c / eps) for c in v.co)
		if key in cells:
			root[find(v.index)] = find(cells[key])
		else:
			cells[key] = v.index
	for e in me.edges:
		root[find(e.vertices[0])] = find(e.vertices[1])
	out = {}
	for p in me.polygons:
		out.setdefault(find(p.vertices[0]), []).append(p.index)
	return out.values()


def box_node(me, faces):
	pts = [me.vertices[i].co for f in faces for i in me.polygons[f].vertices]
	for node, lo, hi in R.get('boxes', []):
		if all(lo[i] <= p[i] <= hi[i] for p in pts for i in range(3)):
			return node
	return 'body'


def only(o, faces):
	copy = o.copy()
	copy.data = o.data.copy()
	bpy.context.scene.collection.objects.link(copy)
	bm = bmesh.new()
	bm.from_mesh(copy.data)
	bm.faces.ensure_lookup_table()
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in faces], context='FACES')
	bm.to_mesh(copy.data)
	bm.free()
	return copy


groups = {}
for o in meshes:
	part = next((node for node, prefixes in R.get('parts', {}).items() if o.name.startswith(tuple(prefixes))), None)
	if part is not None:
		groups.setdefault(part, []).append(o)
		continue
	size = max(o.dimensions)
	by_node = {}
	for faces in islands(o.data, max(size, 1e-6) * 2e-5):
		by_node.setdefault(box_node(o.data, faces), set()).update(faces)
	for node, faces in by_node.items():
		groups.setdefault(node, []).append(only(o, faces))
	bpy.data.objects.remove(o, do_unlink=True)
for o in groups.pop('drop', []):
	bpy.data.objects.remove(o, do_unlink=True)
for o in [o for o in bpy.data.objects if o.type != 'MESH']:
	bpy.data.objects.remove(o, do_unlink=True)

axis = R['muzzle']
turn = {'-Y': Matrix.Rotation(math.pi, 4, 'Z'), '+Y': Matrix.Identity(4), '-X': Matrix.Rotation(-math.pi / 2, 4, 'Z'),
	'+X': Matrix.Rotation(math.pi / 2, 4, 'Z')}[axis]
ax = 1 if axis.endswith('Y') else 0
kept = [v.co[ax] for objs in groups.values() for o in objs for v in o.data.vertices]
scale = R['length'] / (max(kept) - min(kept))
to_gun = Matrix.Scale(scale, 4) @ turn @ Matrix.Translation(-Vector(R['grip']))
mirror = R.get('mirror', False)
if mirror:
	to_gun = Matrix.Diagonal((-1.0, 1.0, 1.0, 1.0)) @ to_gun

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
	ob.data.transform(to_gun)
	if mirror:
		ob.data.flip_normals()
		for layer in ob.data.uv_layers:
			for d in layer.uv:
				d.vector.x = 1.0 - d.vector.x
	ob.parent = root
	vs = [v.co for v in ob.data.vertices]
	print('NODE', part, 'tris', sum(len(p.vertices) - 2 for p in ob.data.polygons),
		'bounds', [round(min(v[i] for v in vs), 3) for i in range(3)], [round(max(v[i] for v in vs), 3) for i in range(3)])

normals = set()
for m in bpy.data.materials:
	if m.use_nodes:
		for n in m.node_tree.nodes:
			if n.type == 'NORMAL_MAP':
				for link in n.inputs['Color'].links:
					if link.from_node.type == 'TEX_IMAGE' and link.from_node.image:
						normals.add(link.from_node.image.name)
for img in bpy.data.images:
	if img.size[0] == 0:
		continue
	if mirror:
		import numpy as np
		w, h = img.size
		a = np.empty(w * h * 4, np.float32)
		img.pixels.foreach_get(a)
		a = a.reshape(h, w, 4)[:, ::-1].copy()
		if img.name in normals:
			a[:, :, 0] = 1.0 - a[:, :, 0]
		img.pixels.foreach_set(a.ravel())
		img.update()
	if max(img.size) > TEX:
		img.scale(*(int(v * TEX / max(img.size)) for v in img.size))
	print('IMAGE', img.name, tuple(img.size), 'normal' if img.name in normals else '')
	img.pack()

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=92,
	export_yup=True, export_apply=True)
print('WROTE', OUT)
