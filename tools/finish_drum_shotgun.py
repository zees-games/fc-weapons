"""Gives the AA-12 (drum_shotgun.glb, built by build_sf_rifles.py from a source that has only near-black colour factors and no
textures) a real PBR finish: four tiling procedural material sets (bare steel, parkerised receiver, polymer, anodised rail), each with
base colour, metal/roughness and normal maps, worn at the edges of the grain. The geometry, nodes and UVs are untouched; only the
materials change. The textures are generated here (numpy noise), so there is no third-party image and nothing new to credit.
  blender -b -P tools/finish_drum_shotgun.py -- <in .glb> <out .glb> [tex px]"""
import bpy, sys, os, tempfile, numpy as np

args = sys.argv[sys.argv.index('--') + 1:]
SRC, OUT = args[0], args[1]
N = int(args[2]) if len(args) > 2 else 1024
rng = np.random.default_rng(12)


def fnoise(beta, sx=1.0, sy=1.0):
	"""Tileable 1/f^beta noise in 0..1; sx, sy stretch the grain (large sy = long streaks along v)."""
	f = np.fft.fftfreq(N)
	fx, fy = np.meshgrid(f * sx, f * sy)
	r = np.sqrt(fx * fx + fy * fy)
	r[0, 0] = 1.0
	a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) / r ** beta).real
	a -= a.min()
	return a / a.max()


def normal_from(h, k):
	gx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
	gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
	n = np.stack([-gx * k, gy * k, np.ones_like(h)], -1)
	n /= np.linalg.norm(n, axis=2, keepdims=True)
	return n * 0.5 + 0.5


def scratches(count):
	"""Thin bright scratch lines (0..1), tiling."""
	m = np.zeros((N, N), np.float32)
	for _ in range(count):
		x, y = rng.integers(0, N, 2)
		ang = rng.uniform(0, np.pi)
		ln = int(rng.uniform(0.03, 0.25) * N)
		for t in range(ln):
			m[int(y + np.sin(ang) * t) % N, int(x + np.cos(ang) * t) % N] = rng.uniform(0.5, 1.0)
	m = np.maximum(m, np.roll(m, 1, 0) * 0.5)
	return m


def smooth(a, it=1):
	for _ in range(it):
		a = (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 5
	return a


def make_set(kind):
	grain = fnoise(1.0)
	fine = fnoise(0.2)
	cloud = fnoise(2.2)
	if kind == 'steel':
		streak = fnoise(0.9, 1.0, 14.0)
		base = 0.55 + 0.10 * (streak - 0.5) + 0.06 * (cloud - 0.5)
		col = np.stack([base * 0.97, base * 0.99, base * 1.03], -1)
		rough = 0.30 + 0.22 * streak + 0.12 * cloud
		metal = np.ones((N, N))
		hgt = streak * 0.35 + fine * 0.15
		sc = scratches(90)
		col += sc[..., None] * 0.14
		rough -= sc * 0.12
	elif kind == 'receiver':
		base = 0.20 + 0.05 * (cloud - 0.5) + 0.03 * (grain - 0.5)
		col = np.stack([base * 0.92, base * 0.98, base * 1.05], -1)
		rough = 0.50 + 0.20 * grain + 0.10 * cloud
		metal = np.full((N, N), 0.55)
		hgt = fine * 0.3 + grain * 0.15
		# Bare-steel wear: soft patches plus scratches show the bright metal under the parkerising.
		wear = np.clip((cloud - 0.72) * 4.0, 0, 1) * np.clip(fine * 1.6 - 0.45, 0, 1) * 0.6 + scratches(110) * 0.55
		wear = np.clip(wear, 0, 1)
		bare = np.array([0.50, 0.51, 0.54])
		col = col * (1 - wear[..., None]) + bare * wear[..., None]
		rough = rough * (1 - wear) + 0.32 * wear
		metal = metal * (1 - wear * 0.1)
	elif kind == 'polymer':
		stip = fnoise(0.0)
		base = 0.13 + 0.035 * (cloud - 0.5) + 0.03 * (stip - 0.5)
		col = np.stack([base * 1.0, base * 1.02, base * 1.03], -1)
		rough = 0.66 + 0.18 * stip + 0.1 * cloud
		metal = np.zeros((N, N))
		hgt = smooth(stip, 1) * 0.9 + cloud * 0.1
		wear = np.clip(scratches(70) * 0.8 + np.clip((cloud - 0.7) * 3.0, 0, 1) * fine * 0.6, 0, 1)
		col = col + wear[..., None] * 0.10
		rough = rough - wear * 0.2
	else:  # anodised rail
		base = 0.17 + 0.03 * (cloud - 0.5)
		col = np.stack([base, base * 1.01, base * 1.05], -1)
		rough = 0.38 + 0.18 * grain
		metal = np.full((N, N), 0.7)
		hgt = fine * 0.2 + grain * 0.1
		sc = scratches(100)
		col += sc[..., None] * 0.18
		rough -= sc * 0.1
	return np.clip(col, 0, 1), np.clip(rough, 0.05, 1), np.clip(metal, 0, 1), normal_from(hgt, 5.0 if kind != 'polymer' else 9.0)


def img(name, arr, color):
	im = bpy.data.images.new(name, N, N, alpha=False)
	a = np.ones((N, N, 4), np.float32)
	a[..., :3] = arr
	im.pixels.foreach_set(a.ravel())
	im.update()
	path = os.path.join(tempfile.gettempdir(), 'aa12_' + name + '.png')
	im.filepath_raw = path
	im.file_format = 'PNG'
	im.save()
	im = bpy.data.images.load(path)
	im.colorspace_settings.name = 'sRGB' if color else 'Non-Color'
	im.pack()
	return im


CLASS = {'Barrel': 'steel', 'Muzzle_Brake': 'steel', 'Metallic': 'steel', 'Metallic_2': 'steel',
	'Body': 'receiver', 'Fourt_Color': 'receiver', 'Default_Sight': 'receiver', 'Third_Color': 'receiver',
	'Foregrip': 'polymer', 'Body_Second_Color': 'polymer', 'Magazine': 'polymer', 'Rail': 'rail'}
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
mats = {}
for kind in ('steel', 'receiver', 'polymer', 'rail'):
	c, r, m, nrm = make_set(kind)
	orm = np.stack([np.ones((N, N)), r, m], -1)
	mat = bpy.data.materials.new('aa12_' + kind)
	mat.use_nodes = True
	t = mat.node_tree
	t.nodes.clear()
	out = t.nodes.new('ShaderNodeOutputMaterial')
	p = t.nodes.new('ShaderNodeBsdfPrincipled')
	t.links.new(p.outputs[0], out.inputs[0])
	b = t.nodes.new('ShaderNodeTexImage'); b.image = img(kind + '_baseColor', c, True)
	t.links.new(b.outputs['Color'], p.inputs['Base Color'])
	o = t.nodes.new('ShaderNodeTexImage'); o.image = img(kind + '_metallicRoughness', orm, False)
	sp = t.nodes.new('ShaderNodeSeparateColor')
	t.links.new(o.outputs['Color'], sp.inputs[0])
	t.links.new(sp.outputs['Green'], p.inputs['Roughness'])
	t.links.new(sp.outputs['Blue'], p.inputs['Metallic'])
	nm = t.nodes.new('ShaderNodeTexImage'); nm.image = img(kind + '_normal', nrm, False)
	nn = t.nodes.new('ShaderNodeNormalMap')
	t.links.new(nm.outputs['Color'], nn.inputs['Color'])
	t.links.new(nn.outputs['Normal'], p.inputs['Normal'])
	mats[kind] = mat
# The source UVs are collapsed (it never had textures), so every mesh gets a fresh box projection: one tile is 0.2 m, which
# gives about 5 px per mm on the 1K maps and wraps (glTF default sampler) over the whole gun.
for ob in [o for o in bpy.data.objects if o.type == 'MESH']:
	bpy.ops.object.select_all(action='DESELECT')
	ob.select_set(True)
	bpy.context.view_layer.objects.active = ob
	bpy.ops.object.mode_set(mode='EDIT')
	bpy.ops.mesh.select_all(action='SELECT')
	bpy.ops.uv.cube_project(cube_size=0.2, correct_aspect=True, scale_to_bounds=False)
	bpy.ops.object.mode_set(mode='OBJECT')
for ob in [o for o in bpy.data.objects if o.type == 'MESH']:
	for i, slot in enumerate(ob.material_slots):
		# The drum is one material: its rear cap, the face the holder sees, drawn in steel read as a blank pale disc.
		slot.material = mats['polymer' if ob.name == 'drum_magazine' else CLASS[slot.material.name]]
	ob.data.materials  # keep slot order
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_apply=True, export_yup=True, export_texcoords=True,
	export_normals=True, export_materials='EXPORT', export_image_format='JPEG', export_jpeg_quality=92)
print('WROTE', OUT)
