"""Own-work models of the modern guns that have no free source good enough: blender -b -P tools/build_modern_own.py -- <id> <dir>
writes <dir>/<id>.glb in Godot space (origin at the top of the pistol grip, muzzle -Z) with flat materials, one node per moving part;
tools/build_modern_heavy.py then unwraps it and bakes its textures (RECIPES[id]). Shapes follow photographs of the real guns."""
import bpy, bmesh, os, sys, math

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blender_mesh_kit as kit
from blender_mesh_kit import Mesh, box, lathe, screw, chamfered_tube, chamfered_ring

# Linear base colours; a name starting `steel` or `polymer` picks that finish in the bake, any other is a painted or anodised coat.
kit.MATS.update({
	'steel': ((0.035, 0.035, 0.037), 0.8, 0.4), 'steel_bare': ((0.16, 0.16, 0.17), 0.9, 0.3),
	'polymer_black': ((0.022, 0.022, 0.024), 0.0, 0.75), 'polymer_tan': ((0.23, 0.165, 0.090), 0.0, 0.7),
	'polymer_od': ((0.070, 0.085, 0.040), 0.0, 0.7), 'coat_black': ((0.030, 0.030, 0.033), 0.4, 0.5),
	'coat_tan': ((0.27, 0.185, 0.095), 0.3, 0.55), 'coat_od': ((0.085, 0.098, 0.048), 0.3, 0.55),
	'coat_carbon': ((0.018, 0.020, 0.018), 0.1, 0.5), 'coat_band': ((0.55, 0.36, 0.03), 0.1, 0.5),
})


def ext(profile, width, mat, x=0.0, bevel=0.0012):
	"""A side outline [(z, y)...] pressed out `width` across the gun about x, edges rounded."""
	b = bmesh.new()
	face = b.faces.new([b.verts.new((x - width / 2, y, z)) for z, y in profile])
	out = bmesh.ops.extrude_face_region(b, geom=[face])
	for v in [g for g in out['geom'] if isinstance(g, bmesh.types.BMVert)]:
		v.co.x += width
	bmesh.ops.recalc_face_normals(b, faces=b.faces)
	bevel = min(bevel, width * 0.3)
	if bevel > 0.0002:
		bmesh.ops.bevel(b, geom=list(b.edges), offset=bevel, offset_type='OFFSET', segments=2, profile=0.6, affect='EDGES', clamp_overlap=True)
	b.verts.index_update()
	m = Mesh(mat).add([tuple(v.co) for v in b.verts], [tuple(v.index for v in f.verts) for f in b.faces])
	b.free()
	return m


class Gun:
	def __init__(s):
		s.parts = []

	def put(s, node, *meshes):
		s.parts += [(node, m) for m in meshes]

	def ext(s, node, profile, width, mat, x=0.0, bevel=0.0012):
		s.put(node, ext(profile, width, mat, x, bevel))

	def box(s, node, mat, size, at, turn=None, bevel=None):
		s.put(node, box(*size, mat, bevel).xf(turn, at))

	def cyl(s, node, mat, r, z0, z1, y, x=0.0, r_front=0.0, segs=32, chamfer=None, teeth=0, depth=0.0):
		s.put(node, chamfered_tube(r, r_front or r, abs(z1 - z0), mat, chamfer, segs, teeth, depth).xf(None, (x, y, (z0 + z1) / 2)))

	def ring(s, node, mat, r_out, r_in, z0, z1, y, x=0.0, segs=32, teeth=0, depth=0.0):
		s.put(node, chamfered_ring(r_out, abs(z1 - z0), r_in, mat, None, segs, teeth, depth).xf(None, (x, y, (z0 + z1) / 2)))

	def bore(s, node, r_out, r_in, z, y, x=0.0, mat='steel'):
		"""A crowned muzzle: a lip ring and the dark bore set back inside it."""
		s.ring(node, mat, r_out, r_in, z, z + 0.006, y, x)
		s.cyl(node, 'bore', r_in, z + 0.0025, z + 0.006, y, x, chamfer=0.0002)

	def rod(s, node, mat, r, a, b, segs=16):
		"""A round bar from point a to point b."""
		d = [b[i] - a[i] for i in range(3)]
		n = math.sqrt(sum(v * v for v in d))
		tube = chamfered_tube(r, r, n, mat, None, segs)
		pitch = -math.degrees(math.asin(d[1] / n))
		yaw = math.degrees(math.atan2(d[0], d[2]))
		s.put(node, tube.xf([('x', pitch), ('y', yaw)], [(a[i] + b[i]) / 2 for i in range(3)]))

	def pin(s, node, side, x, y, z, r, mat='steel_bare'):
		s.put(node, screw((side * x, y, z), (side, 0, 0), r, mat))

	def pins(s, node, x, points, r, mat='steel_bare'):
		for side in (-1, 1):
			for y, z in points:
				s.pin(node, side, x, y, z, r, mat)

	def rail(s, node, mat, z0, z1, y, x=0.0, width=0.0212):
		"""A Picatinny rail with its top face at y: a web and 10 mm pitch teeth with their slots."""
		h = width / 2
		s.box(node, mat, (width * 0.74, 0.0055, z1 - z0), (x, y - 0.0057, (z0 + z1) / 2), bevel=0.0004)
		n = max(1, int((z1 - z0 + 0.0048) / 0.0100))
		start = (z0 + z1) / 2 - (n * 0.0100 - 0.0048) / 2
		for i in range(n):
			b = bmesh.new()
			face = b.faces.new([b.verts.new((x + px, y + py, start + i * 0.0100)) for px, py in
				((-h * 0.78, -0.0031), (h * 0.78, -0.0031), (h, -0.0018), (h, -0.0010), (h * 0.82, 0.0), (-h * 0.82, 0.0), (-h, -0.0010), (-h, -0.0018))])
			out = bmesh.ops.extrude_face_region(b, geom=[face])
			for v in [g for g in out['geom'] if isinstance(g, bmesh.types.BMVert)]:
				v.co.z += 0.0052
			b.verts.index_update()
			s.put(node, Mesh(mat).add([tuple(v.co) for v in b.verts], [tuple(v.index for v in f.verts) for f in b.faces]))
			b.free()

	def ribs(s, node, mat, size, at, step, count, turn=None):
		for i in range(count):
			s.box(node, mat, size, tuple(at[k] + step[k] * i for k in range(3)), turn, bevel=min(size) * 0.25)

	def slots(s, node, x, y, z0, count, pitch, length, height, mat='bore'):
		"""Lightening slots (M-LOK) let into a side face: a dark capsule just proud of it, both sides."""
		for side in (-1, 1):
			for i in range(count):
				z = z0 + pitch * i
				h = height / 2
				s.ext(node, [(z, y - h), (z + length, y - h), (z + length + h, y), (z + length, y + h), (z, y + h), (z - h, y)], 0.0012, mat, side * x, 0.0002)

	def loop(s, node, mat, x, y, z, r=0.008):
		"""A sling loop standing on a side face."""
		for dz in (-r, r):
			s.rod(node, mat, 0.0022, (x, y, z + dz), (x - 0.007, y, z + dz))
		s.rod(node, mat, 0.0022, (x - 0.007, y, z - r), (x - 0.007, y, z + r))


def band(outer, inner):
	"""The outline of a bent strap (a trigger guard): the outer edge, then the inner edge back."""
	return outer + inner[::-1]


def trigger(g, z, top, mat='steel', width=0.0075, drop=0.024):
	g.ext('trigger', [(z - 0.001, top), (z + 0.007, top), (z + 0.004, top - drop * 0.4), (z + 0.0045, top - drop * 0.75), (z + 0.008, top - drop),
		(z + 0.003, top - drop - 0.002), (z - 0.002, top - drop * 0.7), (z - 0.003, top - drop * 0.35)], width, mat, bevel=0.0014)


def ar_grip(g, mat, top=0.006, z=0.0, rake=0.34, length=0.092, width=0.030):
	"""A raked pistol grip with a beavertail, finger swell and stippled side panels; its top front is at the origin."""
	def at(dz, dy):
		return (z + dz - dy * rake, top + dy)
	g.ext('body', [at(-0.012, 0.004), at(0.040, 0.004), at(0.046, -0.006), at(0.036, -0.014), at(0.034, -0.040), at(0.036, -length),
		at(0.030, -length - 0.006), at(-0.006, -length - 0.006), at(-0.010, -length), at(-0.007, -0.070), at(-0.012, -0.058),
		at(-0.007, -0.046), at(-0.011, -0.033), at(-0.006, -0.018)], width, mat, bevel=0.006)
	for side in (-1, 1):
		g.ext('body', [at(0.002, -0.022), at(0.028, -0.022), at(0.028, -length + 0.010), at(0.000, -length + 0.010)], 0.0016, 'polymer_black', side * width / 2, 0.0006)
		for i in range(11):
			g.ext('body', [at(0.003, -0.026 - i * 0.0056), at(0.027, -0.026 - i * 0.0056), at(0.027, -0.0284 - i * 0.0056), at(0.003, -0.0284 - i * 0.0056)],
				0.0010, mat, side * (width / 2 + 0.0010), 0.0003)


def glock18c(g):
	"""Glock 18C: 114 mm barrel, compensator ports cut in the slide top, the selector on the slide's left rear."""
	steel, poly = 'coat_black', 'polymer_black'
	y = 0.040
	# Slide in three lengths, so the ports are a real opening with the barrel under it.
	for z0, z1 in ((-0.1370, -0.1240), (-0.0780, 0.0490)):
		g.ext('slide', [(z0, 0.0290), (z1, 0.0290), (z1, 0.0550), (z1 - 0.0015, 0.0565), (z0 + 0.0015, 0.0565), (z0, 0.0550)], 0.0255, steel, bevel=0.0022)
	for side in (-1, 1):
		g.ext('slide', [(-0.1250, 0.0290), (-0.0770, 0.0290), (-0.0770, 0.0545), (-0.1250, 0.0545)], 0.0078, steel, side * 0.0089, 0.0012)
	g.box('slide', steel, (0.0100, 0.0022, 0.004), (0, 0.0540, -0.1005))
	g.cyl('body', 'steel_bare', 0.0072, -0.1365, -0.0750, y)
	for i in range(4):
		z = -0.1190 + i * 0.0105
		g.box('body', 'bore', (0.0052, 0.0012, 0.0052), (0, y + 0.0070, z), bevel=0.0004)
	g.bore('body', 0.0073, 0.0047, -0.1385, y, mat='steel_bare')
	g.ring('slide', steel, 0.0108, 0.0078, -0.1372, -0.1350, y)
	g.cyl('slide', steel, 0.0046, -0.1374, -0.1340, 0.0322)
	g.box('slide', 'bore', (0.0030, 0.0030, 0.001), (0, 0.0322, -0.1375), bevel=0.0008)
	for side in (-1, 1):
		for i in range(8):
			g.box('slide', 'steel', (0.0010, 0.0225, 0.0022), (side * 0.01285, 0.0425, 0.0130 + i * 0.0042), [('x', 0)], 0.0002)
		for i in range(4):
			g.box('slide', 'steel', (0.0009, 0.0150, 0.0018), (side * 0.01282, 0.0400, -0.0990 + i * 0.0040), bevel=0.0002)
	# Ejection port, chamber hood and extractor (right side).
	g.box('slide', 'steel_bare', (0.0050, 0.0140, 0.0330), (0.0106, 0.0495, -0.0300), bevel=0.0006)
	g.box('slide', 'steel_bare', (0.0130, 0.0016, 0.0330), (0.0050, 0.0562, -0.0300), bevel=0.0004)
	g.box('slide', 'steel', (0.0016, 0.0040, 0.0150), (0.0131, 0.0470, -0.0030), bevel=0.0005)
	# Fire selector: the round boss and lever that set the 18C apart.
	g.put('slide', screw((-0.01275, 0.0430, 0.0345), (-1, 0, 0), 0.0068, 'steel', 0.0026))
	g.ext('slide', [(0.0240, 0.0405), (0.0355, 0.0390), (0.0365, 0.0465), (0.0240, 0.0445)], 0.0030, 'steel_bare', -0.0152, 0.0008)
	g.ribs('slide', 'steel', (0.0008, 0.0050, 0.0013), (-0.0169, 0.0425, 0.0255), (0, 0, 0.0025), 3)
	g.put('slide', screw((-0.01275, 0.0500, 0.0265), (-1, 0, 0), 0.0016, 'coat_band', 0.0006))
	g.put('slide', screw((-0.01275, 0.0360, 0.0265), (-1, 0, 0), 0.0016, 'steel_bare', 0.0006))
	# Sights: white-dot front blade, square rear notch.
	g.ext('slide', [(-0.1315, 0.0560), (-0.1245, 0.0560), (-0.1255, 0.0625), (-0.1295, 0.0625)], 0.0036, 'steel', bevel=0.0004)
	g.cyl('slide', 'nickel', 0.0009, -0.1245, -0.1238, 0.0607)
	g.box('slide', 'steel', (0.0170, 0.0030, 0.0100), (0, 0.0578, 0.0380), bevel=0.0006)
	for side in (-1, 1):
		g.box('slide', 'steel', (0.0062, 0.0050, 0.0085), (side * 0.0054, 0.0605, 0.0380), bevel=0.0006)
		g.cyl('slide', 'nickel', 0.0008, 0.0422, 0.0430, 0.0608, side * 0.0050)
	g.box('slide', poly, (0.0150, 0.0165, 0.0020), (0, 0.0430, 0.0495), bevel=0.0006)
	g.cyl('slide', steel, 0.0030, 0.0495, 0.0512, 0.0420)
	# Frame: dust cover with the accessory rail, trigger guard, raked grip.
	g.ext('body', [(-0.1260, 0.0295), (0.0440, 0.0295), (0.0520, 0.0240), (0.0500, 0.0170), (0.0360, 0.0110), (-0.0090, 0.0100),
		(-0.0540, 0.0130), (-0.0580, 0.0180), (-0.1230, 0.0180), (-0.1270, 0.0235)], 0.0275, poly, bevel=0.0028)
	g.ext('body', [(-0.1180, 0.0185), (-0.0660, 0.0185), (-0.0665, 0.0150), (-0.1170, 0.0150)], 0.0212, poly, bevel=0.0006)
	for z in (-0.1100, -0.0980, -0.0860, -0.0740):
		g.ext('body', [(z, 0.0150), (z + 0.0062, 0.0150), (z + 0.0056, 0.0112), (z + 0.0006, 0.0112)], 0.0212, poly, bevel=0.0006)
	g.ext('body', band([(-0.0620, 0.0180), (-0.0630, -0.0140), (-0.0570, -0.0235), (-0.0120, -0.0235), (0.0000, -0.0150)],
		[(-0.0560, 0.0180), (-0.0565, -0.0115), (-0.0520, -0.0180), (-0.0150, -0.0180), (-0.0060, -0.0100)]), 0.0120, poly, bevel=0.0016)
	g.ribs('body', poly, (0.0124, 0.0016, 0.0010), (0, -0.0090, -0.0634), (0, 0.0036, 0), 6)
	def at(dz, dy):
		return (dz - dy * 0.36, 0.012 + dy)
	g.ext('body', [at(-0.0100, 0.0), at(0.0360, 0.0030), at(0.0470, 0.0060), at(0.0500, -0.0010), at(0.0390, -0.0110), at(0.0400, -0.0480),
		at(0.0430, -0.0890), at(0.0400, -0.0920), at(-0.0060, -0.0920), at(-0.0090, -0.0880), at(-0.0075, -0.0680), at(-0.0115, -0.0600),
		at(-0.0075, -0.0520), at(-0.0120, -0.0400), at(-0.0080, -0.0300), at(-0.0140, -0.0140)], 0.0300, poly, bevel=0.0075)
	# The stippled panels: rows of raised pyramids on both sides and the backstrap.
	for side in (-1, 1):
		for row in range(16):
			for col in range(7):
				dz = -0.0010 + col * 0.0052 + (row % 2) * 0.0026
				dy = -0.0260 - row * 0.0036
				z, yy = at(dz, dy)
				g.box('body', poly, (0.0012, 0.0022, 0.0022), (side * 0.01500, yy, z), [('x', 45)], 0.0004)
	for row in range(18):
		z, yy = at(0.0400, -0.022 - row * 0.0036)
		g.box('body', poly, (0.0190, 0.0016, 0.0016), (0, yy, z + 0.0006), [('x', 20)], 0.0004)
	trigger(g, -0.0400, 0.0125, poly, 0.0082, 0.0250)
	g.box('trigger', 'steel', (0.0020, 0.0150, 0.0030), (0, -0.0010, -0.0392), [('x', 8)], 0.0005)
	# Left-side controls: slide stop, takedown tabs, magazine catch and the pins.
	g.ext('body', [(-0.0240, 0.0260), (-0.0020, 0.0285), (0.0040, 0.0255), (-0.0180, 0.0235)], 0.0022, 'steel', -0.0145, 0.0006)
	for side in (-1, 1):
		g.ext('body', [(-0.0590, 0.0240), (-0.0500, 0.0240), (-0.0510, 0.0200), (-0.0580, 0.0200)], 0.0016, 'steel', side * 0.0140, 0.0004)
	g.put('body', screw((-0.0150, -0.0040, 0.0040), (-1, 0, 0), 0.0050, poly, 0.0022))
	g.pins('body', 0.01370, [(0.0215, -0.0420), (0.0230, -0.0260)], 0.0021)
	g.pins('body', 0.01500, [(0.0130, 0.0280)], 0.0019)
	# Magazine: the body inside the grip and the wide floor plate under it.
	g.ext('magazine', [at(0.0020, -0.0050), at(0.0300, -0.0050), at(0.0340, -0.0920), at(0.0010, -0.0920)], 0.0220, 'steel', bevel=0.0030)
	g.ext('magazine', [at(-0.0090, -0.0915), at(0.0440, -0.0915), at(0.0470, -0.1010), at(0.0430, -0.1050), at(-0.0100, -0.1050), at(-0.0120, -0.0980)],
		0.0320, poly, bevel=0.0030)
	for i in range(3):
		z, yy = at(0.0100 + i * 0.008, -0.0983)
		g.box('magazine', 'steel', (0.0330, 0.0012, 0.0026), (0, yy, z), bevel=0.0003)
	for i in range(5):
		z, yy = at(0.0180, -0.02 - i * 0.014)
		g.box('magazine', 'brass', (0.0224, 0.0032, 0.0032), (0, yy, z), bevel=0.0012)
	g.cyl('magazine', 'brass', 0.0047, -0.0050, 0.0110, 0.0100, segs=20)
	g.cyl('magazine', 'copper', 0.0045, -0.0120, -0.0045, 0.0100, r_front=0.0020, segs=20)


def carl_gustaf(g):
	"""Carl Gustaf M4: 84 mm recoilless, 950 mm, carbon-wrapped tube, hinged venturi breech, two grips and a shoulder pad."""
	y, tube = 0.085, 'coat_od'
	front, back = -0.430, 0.305
	g.cyl('body', tube, 0.0485, front + 0.030, back - 0.020, y, segs=48)
	g.ring('body', 'coat_black', 0.0555, 0.0420, front, front + 0.045, y, segs=48)
	g.ring('body', 'steel', 0.0575, 0.0420, front + 0.004, front + 0.014, y, segs=48)
	g.cyl('body', 'bore', 0.0421, front + 0.030, front + 0.036, y, segs=48, chamfer=0.0005)
	for i in range(14):
		a = math.radians(i * 360 / 14)
		g.rod('body', 'bore', 0.0013, (0.041 * math.cos(a), y + 0.041 * math.sin(a), front + 0.004), (0.041 * math.cos(a + 0.35), y + 0.041 * math.sin(a + 0.35), front + 0.030), 8)
	# Carbon winding between the reinforcing bands, and the yellow HE band.
	g.cyl('body', 'coat_carbon', 0.0495, -0.300, -0.175, y, segs=48)
	g.cyl('body', 'coat_carbon', 0.0495, 0.105, 0.230, y, segs=48)
	for z, w, m, r in ((-0.318, 0.018, 'coat_black', 0.0512), (-0.172, 0.014, 'coat_black', 0.0515), (-0.030, 0.012, 'coat_black', 0.0512),
			(0.092, 0.014, 'coat_black', 0.0515), (0.232, 0.018, 'coat_black', 0.0512), (-0.352, 0.007, 'coat_band', 0.0490)):
		g.ring('body', m, r, 0.047, z, z + w, y, segs=48)
	# Breech: the lock ring, the flared venturi that swings aside to load, its hinge and lever.
	g.ring('body', 'steel', 0.0580, 0.046, back - 0.050, back - 0.020, y, segs=48, teeth=24, depth=0.04)
	g.ring('breech', 'coat_black', 0.0560, 0.040, back - 0.020, back + 0.045, y, segs=48)
	bell = [(0.0400, back + 0.045), (0.0520, back + 0.045), (0.0530, back + 0.065), (0.0600, back + 0.110), (0.0720, back + 0.165), (0.0810, back + 0.205),
		(0.0835, back + 0.212), (0.0835, back + 0.222), (0.0765, back + 0.222), (0.0700, back + 0.190), (0.0520, back + 0.115), (0.0400, back + 0.065)]
	g.put('breech', lathe(bell, 'coat_black', 48, 'z', closed=True).xf(None, (0, y, 0)))
	g.ring('breech', 'steel', 0.0850, 0.0780, back + 0.210, back + 0.220, y, segs=48)
	g.cyl('breech', 'bore', 0.0405, back + 0.050, back + 0.056, y, segs=48, chamfer=0.0005)
	g.box('body', 'steel', (0.020, 0.030, 0.050), (0.056, y - 0.010, back - 0.022), bevel=0.003)
	g.rod('body', 'steel_bare', 0.0085, (0.064, y - 0.040, back - 0.015), (0.064, y + 0.022, back - 0.015))
	g.box('breech', 'steel', (0.018, 0.022, 0.050), (0.060, y - 0.010, back + 0.008), bevel=0.003)
	g.rod('breech', 'steel', 0.0050, (-0.052, y + 0.020, back + 0.010), (-0.066, y - 0.030, back - 0.030))
	g.put('breech', lathe([(0, -0.009), (0.008, -0.006), (0.009, 0.006), (0, 0.009)], 'polymer_black', 20).xf(None, (-0.067, y - 0.033, back - 0.033)))
	# Fire control: trigger grip with the safety, then the front support grip.
	g.ext('body', [(-0.075, y - 0.044), (0.075, y - 0.044), (0.062, 0.004), (-0.060, 0.004)], 0.040, 'coat_black', bevel=0.005)
	g.ring('body', 'coat_black', 0.0525, 0.047, -0.072, -0.040, y, segs=48)
	g.ring('body', 'coat_black', 0.0525, 0.047, 0.040, 0.072, y, segs=48)
	ar_grip(g, 'polymer_black')
	g.ext('body', band([(-0.052, 0.006), (-0.052, -0.030), (-0.040, -0.040), (0.000, -0.038), (0.006, -0.028)],
		[(-0.045, 0.006), (-0.045, -0.027), (-0.037, -0.033), (-0.003, -0.031), (0.000, -0.024)]), 0.014, 'coat_black', bevel=0.0015)
	trigger(g, -0.026, 0.008)
	g.put('body', screw((-0.0205, 0.020, 0.022), (-1, 0, 0), 0.0065, 'steel', 0.003))
	g.box('body', 'coat_band', (0.0015, 0.004, 0.012), (-0.0225, 0.022, 0.030), [('x', 30)], 0.0004)
	g.pins('body', 0.0200, [(0.022, -0.045), (0.016, -0.005), (0.030, 0.048)], 0.0032)
	# Front grip on its clamp: ribbed vertical handle.
	g.ring('body', 'coat_black', 0.0540, 0.047, -0.238, -0.206, y, segs=48)
	g.box('body', 'coat_black', (0.030, 0.022, 0.034), (0, y - 0.058, -0.222), bevel=0.004)
	g.rod('body', 'polymer_black', 0.0155, (0, y - 0.064, -0.222), (0, -0.068, -0.205), 24)
	for i in range(8):
		t = i / 7.0
		z = -0.2205 + 0.0125 * t
		g.box('body', 'polymer_black', (0.034, 0.0045, 0.034), (0, 0.004 - i * 0.0095, z), bevel=0.0022)
	g.pins('body', 0.0150, [(y - 0.058, -0.222)], 0.0040)
	# Shoulder rest and cheek pad.
	g.ring('body', 'coat_black', 0.0535, 0.047, 0.128, 0.156, y, segs=48)
	g.box('body', 'coat_black', (0.028, 0.050, 0.020), (0, y - 0.070, 0.142), bevel=0.004)
	g.ext('body', [(0.108, 0.000), (0.122, -0.012), (0.165, -0.012), (0.188, 0.006), (0.176, 0.008), (0.160, -0.002), (0.128, -0.002), (0.118, 0.008)], 0.062, 'polymer_black', bevel=0.004)
	g.ribs('body', 'polymer_black', (0.064, 0.003, 0.005), (0, -0.013, 0.126), (0, 0, 0.009), 5)
	g.ext('body', [(-0.005, y - 0.020), (0.085, y - 0.020), (0.080, y + 0.022), (0.005, y + 0.022)], 0.016, 'polymer_black', -0.052, 0.006)
	# Sight mounts: a rail up and to the left, the folding iron sights, sling loops, stencil plate.
	g.box('body', 'coat_black', (0.022, 0.030, 0.150), (-0.030, y + 0.042, -0.075), [('z', 35)], 0.003)
	g.rail('body', 'coat_black', -0.170, 0.030, y + 0.064, -0.040)
	g.rail('body', 'coat_black', -0.300, -0.245, y + 0.058)
	for z, h in ((-0.335, 0.040), (-0.045, 0.040)):
		g.box('body', 'steel', (0.012, 0.014, 0.026), (-0.052, y + 0.022, z), bevel=0.002)
		g.box('body', 'steel', (0.004, h, 0.006), (-0.060, y + 0.022 + h / 2, z), bevel=0.001)
	g.ring('body', 'steel', 0.0001 + 0.0060, 0.0030, -0.047, -0.043, y + 0.068, -0.060)
	g.box('body', 'nickel', (0.0016, 0.008, 0.004), (-0.060, y + 0.066, -0.335), bevel=0.0004)
	g.loop('body', 'steel', -0.050, y - 0.008, -0.375)
	g.loop('body', 'steel', -0.050, y - 0.008, 0.200)
	g.box('body', 'nickel', (0.001, 0.022, 0.060), (-0.0495, y + 0.002, 0.035), bevel=0.0003)
	for i in range(4):
		g.box('body', 'coat_black', (0.0008, 0.002, 0.046 - 0.008 * (i % 2)), (-0.0502, y + 0.009 - i * 0.0047, 0.035), bevel=0.0001)


def m2010(g):
	"""M2010 ESR: tan AICS-pattern chassis with a folding skeleton stock, octagonal railed handguard, fluted 610 mm barrel and brake."""
	y, tan = 0.048, 'coat_tan'
	# Receiver and top rail.
	g.cyl('body', 'steel', 0.0190, -0.165, 0.040, y)
	g.ext('body', [(-0.165, 0.012), (0.045, 0.012), (0.045, 0.040), (-0.165, 0.040)], 0.036, tan, bevel=0.004)
	g.rail('body', 'coat_black', -0.170, 0.040, y + 0.0255)
	g.box('body', 'coat_black', (0.016, 0.008, 0.205), (0, y + 0.0165, -0.065), bevel=0.001)
	g.box('body', 'steel_bare', (0.004, 0.015, 0.072), (0.0178, y + 0.004, -0.075), bevel=0.001)
	g.box('body', 'bore', (0.003, 0.009, 0.060), (0.0192, y + 0.004, -0.075), bevel=0.0005)
	# Magazine well and trigger housing.
	g.ext('body', [(-0.150, 0.014), (-0.055, 0.014), (-0.062, -0.028), (-0.143, -0.028)], 0.040, tan, bevel=0.004)
	g.ext('body', [(-0.060, 0.014), (0.050, 0.014), (0.048, -0.002), (-0.060, -0.008)], 0.034, tan, bevel=0.003)
	ar_grip(g, 'polymer_tan')
	g.ext('body', band([(-0.058, -0.004), (-0.058, -0.030), (-0.048, -0.038), (-0.004, -0.036), (0.004, -0.028)],
		[(-0.052, -0.004), (-0.052, -0.028), (-0.045, -0.032), (-0.006, -0.030), (-0.002, -0.025)]), 0.012, tan, bevel=0.0014)
	trigger(g, -0.030, 0.000)
	g.box('body', 'steel', (0.006, 0.020, 0.008), (0, -0.016, -0.054), [('x', -20)], 0.0015)
	g.pins('body', 0.0185, [(0.000, -0.020), (0.004, 0.030), (0.000, -0.138), (-0.018, -0.138), (0.000, -0.068)], 0.0034)
	# Octagonal handguard with rails on three faces and two rows of slots.
	def octagon(r, z0, z1, mat, cy):
		pts = [(r * math.cos(math.radians(22.5 + 45 * i)), cy + r * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
		v = [(x, yy, z) for z in (z0, z1) for x, yy in pts]
		f = [(i, (i + 1) % 8, (i + 1) % 8 + 8, i + 8) for i in range(8)] + [tuple(range(7, -1, -1)), tuple(range(8, 16))]
		return Mesh(mat).add(v, f)
	g.put('body', octagon(0.0305, -0.500, -0.165, tan, y - 0.006))
	g.put('body', octagon(0.0318, -0.508, -0.496, 'coat_black', y - 0.006))
	g.put('body', octagon(0.0318, -0.180, -0.163, tan, y - 0.006))
	g.box('body', 'bore', (0.026, 0.026, 0.002), (0, y - 0.004, -0.5085), bevel=0.009)
	g.rail('body', 'coat_black', -0.500, -0.170, y + 0.0255)
	g.slots('body', 0.0284, y - 0.006, -0.470, 6, 0.050, 0.030, 0.0072)
	for side in (-1, 1):
		for i in range(6):
			g.box('body', 'bore', (0.0012, 0.0062, 0.030), (side * 0.0205, y - 0.0265, -0.455 + 0.050 * i), [('z', side * 45)], 0.0004)
		g.pins('body', 0.0284, [(y + 0.004, -0.190), (y - 0.016, -0.190)], 0.0036, 'steel')
	g.rail('body', 'coat_black', -0.495, -0.420, y - 0.030 - 0.0057 + 0.0005)
	# Barrel with flutes, thread collar and the baffled muzzle brake.
	g.cyl('body', 'steel', 0.0150, -0.530, -0.165, y)
	g.cyl('body', 'steel', 0.0118, -0.742, -0.525, y)
	for i in range(6):
		a = math.radians(60 * i)
		g.rod('body', 'bore', 0.0018, (0.0106 * math.cos(a), y + 0.0106 * math.sin(a), -0.710), (0.0106 * math.cos(a), y + 0.0106 * math.sin(a), -0.530), 8)
	g.ring('body', 'steel_bare', 0.0135, 0.010, -0.748, -0.738, y, teeth=18, depth=0.06)
	g.cyl('body', 'coat_black', 0.0145, -0.768, -0.748, y)
	for i in range(3):
		z = -0.784 - i * 0.0150
		g.ring('body', 'coat_black', 0.0178, 0.0055, z, z + 0.0085, y)
		for side in (-1, 1):
			g.box('body', 'coat_black', (0.005, 0.030, 0.0085), (side * 0.0110, y, z + 0.0115), bevel=0.001)
	g.bore('body', 0.0178, 0.0052, -0.8225, y, mat='coat_black')
	g.cyl('body', 'bore', 0.009, -0.816, -0.770, y)
	# Stock: hinge, spine, cheek piece on its posts, butt plate and pad, monopod.
	g.box('body', 'coat_black', (0.040, 0.052, 0.026), (0, 0.018, 0.063), bevel=0.004)
	g.rod('body', 'steel_bare', 0.0058, (-0.022, -0.006, 0.066), (-0.022, 0.042, 0.066))
	g.ext('body', [(0.072, 0.000), (0.072, 0.040), (0.300, 0.040), (0.300, 0.014), (0.190, 0.012), (0.110, -0.004)], 0.026, tan, bevel=0.005)
	g.ext('body', [(0.110, -0.010), (0.128, -0.002), (0.270, -0.060), (0.300, -0.058), (0.300, -0.078), (0.262, -0.078), (0.150, -0.036)], 0.022, tan, bevel=0.004)
	g.ext('body', [(0.135, 0.056), (0.275, 0.056), (0.280, 0.078), (0.262, 0.088), (0.150, 0.088), (0.132, 0.074)], 0.036, 'polymer_tan', bevel=0.010)
	for z in (0.165, 0.245):
		g.cyl('body', 'steel', 0.0001 + 0.004, z - 0.004, z + 0.004, 0.047)
		g.rod('body', 'steel_bare', 0.0045, (0, 0.036, z), (0, 0.060, z))
		g.put('body', screw((-0.0135, 0.028, z), (-1, 0, 0), 0.0075, 'coat_black', 0.006))
	g.ext('body', [(0.296, 0.064), (0.322, 0.064), (0.322, -0.086), (0.296, -0.086)], 0.036, 'coat_black', bevel=0.005)
	g.ext('body', [(0.320, 0.066), (0.342, 0.062), (0.346, 0.010), (0.340, -0.084), (0.320, -0.088)], 0.038, 'polymer_black', bevel=0.007)
	g.ribs('body', 'polymer_black', (0.040, 0.0035, 0.006), (0, 0.054, 0.343), (0, -0.0115, 0), 12)
	g.cyl('body', 'coat_black', 0.0090, 0.262, 0.290, -0.072, segs=24, teeth=16, depth=0.08)
	g.loop('body', 'steel', -0.013, 0.022, 0.225)
	g.loop('body', 'steel', -0.029, y - 0.010, -0.450)
	# Bolt: shroud, body, swept handle with its knob.
	g.cyl('bolt', 'steel_bare', 0.0095, -0.040, 0.052, y)
	g.cyl('bolt', 'coat_black', 0.0135, 0.040, 0.070, y)
	g.cyl('bolt', 'steel', 0.0070, 0.070, 0.080, y)
	g.rod('bolt', 'steel', 0.0060, (0.008, y, 0.020), (0.040, y - 0.006, 0.022))
	g.rod('bolt', 'steel', 0.0050, (0.038, y - 0.006, 0.022), (0.056, y - 0.030, 0.032))
	g.put('bolt', lathe([(0, -0.016), (0.0085, -0.013), (0.0115, 0.0), (0.0100, 0.012), (0, 0.015)], 'polymer_black', 24, 'z', teeth=14, depth=0.05).xf([('x', 45), ('y', 30)], (0.060, y - 0.037, 0.036)))
	# Detachable five-round magazine.
	g.ext('magazine', [(-0.140, 0.008), (-0.064, 0.008), (-0.068, -0.070), (-0.138, -0.070)], 0.026, 'steel', bevel=0.003)
	g.ext('magazine', [(-0.143, -0.068), (-0.063, -0.068), (-0.064, -0.082), (-0.142, -0.082)], 0.032, 'coat_black', bevel=0.003)
	for side in (-1, 1):
		for z in (-0.122, -0.102, -0.082):
			g.box('magazine', 'steel_bare', (0.0012, 0.050, 0.004), (side * 0.0132, -0.040, z), bevel=0.0004)
	g.cyl('magazine', 'brass', 0.0067, -0.135, -0.078, 0.012, segs=20)
	g.cyl('magazine', 'copper', 0.0040, -0.150, -0.135, 0.012, r_front=0.0012, segs=20)


def m26_mass(g):
	"""M26 MASS on its stand-alone stock: toothed breaching muzzle, short 197 mm barrel, straight-pull bolt, five-round box."""
	y, body = 0.052, 'coat_black'
	g.ext('body', [(-0.150, 0.012), (0.052, 0.012), (0.052, 0.068), (0.030, 0.072), (-0.150, 0.072)], 0.042, body, bevel=0.005)
	g.rail('body', body, -0.230, 0.050, y + 0.0310)
	g.box('body', body, (0.020, 0.008, 0.095), (0, y + 0.0230, -0.185), bevel=0.001)
	g.box('body', 'steel_bare', (0.004, 0.020, 0.066), (0.0205, y + 0.002, -0.075), bevel=0.001)
	g.box('body', 'bore', (0.003, 0.013, 0.052), (0.0222, y + 0.002, -0.075), bevel=0.0005)
	for side in (-1, 1):
		g.ext('body', [(-0.140, 0.056), (-0.040, 0.056), (-0.048, 0.064), (-0.132, 0.064)], 0.0016, 'coat_carbon', side * 0.0212, 0.0005)
	g.pins('body', 0.0212, [(0.022, -0.130), (0.022, -0.030), (0.052, 0.036), (0.020, 0.030)], 0.0036)
	# Barrel and the stand-off breacher with its teeth and gas slots.
	g.cyl('body', 'steel', 0.0135, -0.290, -0.150, y)
	g.cyl('body', body, 0.0170, -0.190, -0.150, y, teeth=20, depth=0.05)
	g.ring('body', 'steel', 0.0178, 0.0095, -0.338, -0.285, y)
	for i in range(8):
		a = 45.0 * i + 22.5
		g.put('body', ext([(-0.356, 0.0112), (-0.337, 0.0112), (-0.337, 0.0176), (-0.345, 0.0176)], 0.0062, 'steel', 0.0, 0.0006).xf([('z', a)], (0, y, 0)))
		if i % 2 == 0:
			g.put('body', box(0.0055, 0.002, 0.024, 'bore', 0.0006).xf(None, (0, 0.0176, -0.312)).xf([('z', a - 22.5)], (0, y, 0)))
	g.cyl('body', 'bore', 0.0097, -0.300, -0.296, y, chamfer=0.0003)
	# Magazine tube housing under the barrel and the hand guard.
	g.ext('body', [(-0.232, 0.012), (-0.150, 0.012), (-0.150, 0.042), (-0.240, 0.042)], 0.034, body, bevel=0.006)
	g.rail('body', body, -0.235, -0.160, 0.0075)
	g.ribs('body', body, (0.0355, 0.022, 0.0040), (0, 0.027, -0.224), (0, 0, 0.0105), 7)
	g.rod('body', 'steel', 0.0038, (0, 0.032, -0.280), (0, 0.032, -0.232))
	g.ring('body', 'steel', 0.0172, 0.0130, -0.262, -0.250, y)
	# Magazine well, trigger group, grip.
	g.ext('body', [(-0.128, 0.016), (-0.040, 0.016), (-0.044, -0.014), (-0.124, -0.014)], 0.044, body, bevel=0.004)
	g.ext('body', [(-0.044, 0.016), (0.052, 0.016), (0.048, 0.000), (-0.044, -0.004)], 0.032, body, bevel=0.003)
	ar_grip(g, 'polymer_black')
	g.ext('body', band([(-0.042, 0.000), (-0.042, -0.030), (-0.032, -0.038), (-0.002, -0.036), (0.004, -0.028)],
		[(-0.036, 0.000), (-0.036, -0.027), (-0.029, -0.032), (-0.004, -0.030), (-0.001, -0.025)]), 0.012, body, bevel=0.0014)
	trigger(g, -0.022, 0.000)
	for side in (-1, 1):
		g.pin('body', side, 0.0165, 0.006, 0.006, 0.0058, 'steel')
		g.box('body', 'steel', (0.003, 0.0042, 0.018), (side * 0.0182, 0.0065, 0.013), [('x', -20)], 0.001)
		g.ext('body', [(-0.050, 0.004), (-0.040, 0.004), (-0.042, -0.012), (-0.050, -0.010)], 0.004, 'steel', side * 0.0228, 0.001)
	# Collapsible stock: buffer tube with notches, sliding body, rubber pad, sling plate.
	g.cyl('body', 'coat_black', 0.0148, 0.052, 0.225, 0.040)
	g.ring('body', 'steel', 0.0195, 0.0140, 0.052, 0.064, 0.040, teeth=8, depth=0.12)
	g.ribs('body', 'bore', (0.006, 0.0015, 0.0075), (0, 0.0252, 0.085), (0, 0, 0.019), 6)
	g.ext('body', [(0.125, 0.020), (0.140, 0.058), (0.262, 0.060), (0.262, -0.070), (0.244, -0.074), (0.188, -0.006), (0.135, 0.006)], 0.036, 'polymer_black', bevel=0.007)
	for side in (-1, 1):
		g.ext('body', [(0.170, 0.012), (0.248, 0.012), (0.248, -0.050), (0.215, -0.014)], 0.002, 'bore', side * 0.0180, 0.0006)
		g.ext('body', [(0.155, 0.040), (0.250, 0.042), (0.250, 0.028), (0.165, 0.028)], 0.0024, 'coat_carbon', side * 0.0182, 0.0008)
	g.ext('body', [(0.160, 0.006), (0.200, 0.002), (0.196, -0.012), (0.176, -0.006)], 0.014, 'polymer_black', bevel=0.002)
	g.ext('body', [(0.260, 0.062), (0.280, 0.058), (0.282, -0.066), (0.262, -0.074)], 0.040, 'polymer_black', bevel=0.006)
	g.ribs('body', 'polymer_black', (0.042, 0.0035, 0.005), (0, 0.046, 0.280), (0, -0.0125, 0), 9)
	g.loop('body', 'steel', -0.021, 0.042, 0.040)
	g.loop('body', 'steel', -0.018, 0.012, 0.230)
	# Bolt carrier with the side charging knob, reciprocating in the port.
	g.cyl('bolt', 'steel_bare', 0.0105, -0.098, -0.020, y + 0.001, 0.010)
	g.box('bolt', 'steel', (0.010, 0.012, 0.022), (-0.0235, y - 0.002, -0.030), bevel=0.002)
	g.rod('bolt', 'steel', 0.0048, (-0.024, y - 0.002, -0.030), (-0.042, y - 0.002, -0.030))
	g.put('bolt', lathe([(0, -0.008), (0.0080, -0.007), (0.0085, 0.007), (0, 0.008)], 'polymer_black', 24, 'z', teeth=12, depth=0.08).xf([('y', 90)], (-0.049, y - 0.002, -0.030)))
	# Box magazine, five 12-gauge rounds.
	g.ext('magazine', [(-0.122, 0.014), (-0.046, 0.014), (-0.056, -0.100), (-0.132, -0.100)], 0.030, 'polymer_black', bevel=0.004)
	for side in (-1, 1):
		for i in range(3):
			g.ext('magazine', [(-0.112 + i * 0.022, -0.012), (-0.104 + i * 0.022, -0.012), (-0.111 + i * 0.022, -0.090), (-0.119 + i * 0.022, -0.090)], 0.0016, 'coat_carbon', side * 0.0152, 0.0005)
	g.ext('magazine', [(-0.136, -0.098), (-0.053, -0.098), (-0.055, -0.112), (-0.137, -0.112)], 0.036, 'polymer_black', bevel=0.004)
	g.cyl('magazine', 'hull', 0.0105, -0.110, -0.052, 0.012, segs=24)
	g.cyl('magazine', 'brass', 0.0110, -0.052, -0.040, 0.012, segs=24)


def ksg(g):
	"""Kel-Tec KSG: 663 mm bullpup pump with twin tube magazines under the barrel, full-length top rail and pump grip."""
	y, shell, poly = 0.052, 'coat_black', 'polymer_black'
	# Receiver housing runs from the grip back to the butt; the action is behind the hand.
	g.ext('body', [(-0.070, 0.008), (0.052, 0.008), (0.085, -0.014), (0.262, -0.014), (0.262, 0.074), (-0.070, 0.074)], 0.046, poly, bevel=0.008)
	g.ext('body', [(0.262, 0.078), (0.284, 0.074), (0.286, -0.060), (0.262, -0.064), (0.215, -0.012), (0.262, -0.012)], 0.042, poly, bevel=0.007)
	g.ribs('body', poly, (0.044, 0.0035, 0.005), (0, 0.062, 0.2845), (0, -0.0125, 0), 10)
	g.ext('body', [(0.135, 0.070), (0.250, 0.070), (0.250, 0.084), (0.150, 0.084)], 0.040, poly, bevel=0.006)
	g.rail('body', shell, -0.352, 0.130, y + 0.0375)
	g.box('body', shell, (0.020, 0.010, 0.300), (0, y + 0.026, -0.210), bevel=0.001)
	for side in (-1, 1):
		g.ext('body', [(0.075, 0.000), (0.235, 0.000), (0.245, 0.048), (0.085, 0.048)], 0.0024, shell, side * 0.0230, 0.0008)
		g.ribs('body', poly, (0.0016, 0.038, 0.0050), (side * 0.0246, 0.026, 0.165), (0, 0, 0.0095), 6)
	g.pins('body', 0.0232, [(0.020, -0.050), (0.020, 0.030), (0.060, 0.110), (0.012, 0.240), (0.060, 0.240)], 0.0042)
	# Loading port under the stock and ejection port beside it.
	g.box('body', 'bore', (0.028, 0.004, 0.075), (0, -0.0145, 0.140), bevel=0.001)
	g.box('body', 'steel_bare', (0.020, 0.004, 0.034), (0, -0.0140, 0.108), bevel=0.001)
	g.box('body', 'coat_band', (0.0015, 0.005, 0.014), (-0.0232, 0.062, -0.040), bevel=0.0004)
	# Barrel, tubes, caps and the front barrel band.
	g.cyl('body', 'steel', 0.0128, -0.368, -0.060, y)
	g.bore('body', 0.0130, 0.0092, -0.375, y)
	for side in (-1, 1):
		x = side * 0.0158
		g.cyl('body', 'steel', 0.0138, -0.342, -0.070, 0.0170, x)
		g.cyl('body', shell, 0.0150, -0.366, -0.340, 0.0170, x, teeth=20, depth=0.07)
		g.cyl('body', 'steel_bare', 0.0045, -0.370, -0.365, 0.0170, x)
	g.ext('body', [(-0.338, 0.022), (-0.322, 0.022), (-0.322, 0.072), (-0.338, 0.072)], 0.030, shell, bevel=0.004)
	g.ext('body', [(-0.352, 0.072), (-0.318, 0.072), (-0.322, 0.082), (-0.348, 0.082)], 0.020, shell, bevel=0.001)
	g.loop('body', 'steel', -0.015, 0.052, -0.330)
	g.loop('body', 'steel', -0.023, 0.040, 0.248)
	# Grip, guard, trigger, cross-bolt safety, action release and the tube selector.
	ar_grip(g, poly, top=0.008)
	g.ext('body', band([(-0.060, 0.010), (-0.060, -0.028), (-0.048, -0.038), (-0.002, -0.036), (0.006, -0.026)],
		[(-0.052, 0.010), (-0.052, -0.025), (-0.044, -0.031), (-0.004, -0.029), (0.000, -0.022)]), 0.014, poly, bevel=0.0018)
	trigger(g, -0.030, 0.010)
	for side in (-1, 1):
		g.pin('body', side, 0.0230, 0.030, 0.006, 0.0056, 'steel')
	g.ext('body', [(-0.014, 0.012), (0.000, 0.012), (-0.004, -0.010), (-0.012, -0.008)], 0.006, 'steel', 0.0, 0.0012)
	g.put('body', screw((0.0, -0.0150, 0.066), (0, -1, 0), 0.0070, 'steel', 0.004))
	g.box('body', 'steel', (0.026, 0.005, 0.009), (0, -0.0185, 0.066), bevel=0.0016)
	# Pump: ribbed forend hugging the tubes, angled front grip with its stop.
	g.ext('pump', [(-0.252, -0.012), (-0.118, -0.012), (-0.112, 0.004), (-0.112, 0.030), (-0.252, 0.030)], 0.068, poly, bevel=0.012)
	g.ribs('pump', poly, (0.071, 0.030, 0.0052), (0, 0.010, -0.238), (0, 0, 0.0120), 10)
	g.ext('pump', [(-0.236, -0.010), (-0.170, -0.010), (-0.182, -0.070), (-0.206, -0.074), (-0.214, -0.062), (-0.222, -0.028)], 0.028, poly, bevel=0.008)
	g.ribs('pump', poly, (0.030, 0.0030, 0.030), (0, -0.026, -0.201), (0.0, -0.0085, 0.0015), 5)
	g.box('pump', shell, (0.004, 0.008, 0.070), (-0.0348, 0.022, -0.185), bevel=0.001)
	g.box('pump', 'steel', (0.006, 0.006, 0.060), (0, 0.030, -0.095), bevel=0.001)


GUNS = {f.__name__: f for f in (glock18c, carl_gustaf, m2010, m26_mass, ksg)}

name, out = sys.argv[sys.argv.index('--') + 1:][:2]
gun = Gun()
GUNS[name](gun)
kit.build(name, gun.parts, out)
