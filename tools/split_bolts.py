"""Gives a gun's model the moving parts a shot and a reload work, each a node of its own (the row's `cycle_node`/`bolt_node`):
`bolt`, and on a gun whose model already shows its handle apart, `charging_handle`. Two ways, by what the model has:
- `boxes`: the part is loose shells of `body`; every shell that lies whole inside one of the boxes moves to the new mesh. No
  vertex, UV or texture changes. A dark plate (`well`) goes in behind the port, so a bolt drawn back shows a receiver.
- `port`: the model's port is only a drawn panel. The skin inside the box is cut away (new corners interpolate every vertex
  attribute, so texture and shading run on to the edge), a dark well goes in, and a carrier is built to fill it. `open`: the port is a hole already, so only the carrier is built.
A second run does nothing. Usage: python3 -I tools/split_bolts.py [id..]"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

# model -> boxes round its bolt's shells (low corner, high corner; the model's frame) and the well's centre and size
BOLTS = {
	'm27': {'boxes': [((-0.011, 0.056, -0.157), (0.014, 0.083, -0.058))], 'well': ((-0.0105, 0.069, -0.105), (0.001, 0.027, 0.100))},
	'battle_rifle': {'boxes': [((-0.015, 0.070, -0.190), (0.015, 0.094, -0.104))], 'well': ((-0.0145, 0.082, -0.147), (0.001, 0.024, 0.086))},
	'machine_pistol': {'boxes': [((-0.009, 0.028, -0.106), (0.022, 0.059, 0.002))], 'well': ((-0.0085, 0.044, -0.052), (0.001, 0.030, 0.108))},
	'famas_g2': {'boxes': [((-0.012, 0.030, -0.116), (0.012, 0.077, 0.225))], 'well': ((-0.0095, 0.042, 0.156), (0.001, 0.022, 0.086))},
	'drum_shotgun': {'boxes': [((-0.010, 0.029, -0.156), (0.013, 0.070, -0.009))], 'well': ((-0.0095, 0.050, -0.082), (0.001, 0.040, 0.146))},
	'lmg': {'boxes': [((-0.012, 0.054, -0.226), (0.012, 0.081, -0.148)), ((-0.013, 0.059, -0.079), (0.012, 0.093, -0.063))],
		'charging_handle': [((0.0165, 0.0655, -0.129), (0.055, 0.078, -0.116))], 'well': None},
	'm250': {'boxes': [((-0.011, 0.093, -0.265), (0.011, 0.116, -0.116))], 'well': None,
		'port': ((0.012, 0.1185, -0.212), (0.023, 0.1255, -0.173)), 'face': 0.0130, 'open': True},
	'aug_a3': {'port': ((0.009, 0.0615, 0.131), (0.0135, 0.0710, 0.2135)), 'face': 0.0092},
	'bren2': {'port': ((0.008, 0.0800, -0.160), (0.0125, 0.0955, -0.090)), 'face': 0.0088},
	'bullpup': {'port': ((0.024, 0.0890, 0.005), (0.032, 0.1040, 0.075)), 'face': 0.0250},
	'vss': {'port': ((0.004, 0.0490, -0.134), (0.0125, 0.0620, -0.072)), 'face': 0.0058, 'knob': (0.024, -0.127)},
}


def shells(points, index):
	"""The loose shell each triangle of a primitive belongs to: triangles that share a corner position are one shell."""
	_, weld = np.unique(np.round(points, 5), axis=0, return_inverse=True)
	tris = weld.reshape(-1)[index].reshape(-1, 3)
	label = np.arange(tris.max() + 1)
	while True:
		low = label[tris].min(1)
		new = label.copy()
		for k in range(3):
			np.minimum.at(new, tris[:, k], low)
		new = new[new]
		if (new == label).all():
			return label[tris[:, 0]]
		label = new


def indices(j, binb, tris):
	"""A new index accessor of [tris] (N,3)."""
	while len(binb) % 4:
		binb.append(0)
	data = tris.astype(np.uint32).reshape(-1).tobytes()
	j['bufferViews'].append({'buffer': 0, 'byteOffset': len(binb), 'byteLength': len(data), 'target': 34963})
	binb += data
	j['accessors'].append({'bufferView': len(j['bufferViews']) - 1, 'componentType': 5125, 'count': int(tris.size), 'type': 'SCALAR'})
	return len(j['accessors']) - 1


def used_vertices(j, binb, prim, tris):
	"""[prim] cut to [tris] with only the vertices they use, so the new node's bounds are its own."""
	keep, new = np.unique(tris.reshape(-1), return_inverse=True)
	out = dict(prim, attributes={})
	for name, idx in prim['attributes'].items():
		arr = np.ascontiguousarray(g.accessor(j, binb, idx)[keep])
		while len(binb) % 4:
			binb.append(0)
		data = arr.tobytes()
		j['bufferViews'].append({'buffer': 0, 'byteOffset': len(binb), 'byteLength': len(data), 'target': 34962})
		binb += data
		a = {k: v for k, v in j['accessors'][idx].items() if k in ('componentType', 'type', 'normalized')}
		a.update(bufferView=len(j['bufferViews']) - 1, count=len(keep))
		if name == 'POSITION':
			a.update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
		j['accessors'].append(a)
		out['attributes'][name] = len(j['accessors']) - 1
	out['indices'] = indices(j, binb, new.reshape(-1, 3))
	return out


def cut_port(j, binb, body, box):
	"""Cuts the skin of [body] inside [box]: each triangle is clipped by the box's six planes and the parts outside are kept."""
	world = g.node_world(j, body)
	gone = 0
	for prim in j['meshes'][j['nodes'][body]['mesh']]['primitives']:
		names = list(prim['attributes'])
		cols = [np.asarray(g.accessor(j, binb, prim['attributes'][n])) for n in names]
		cols = [c.reshape(len(c), -1) for c in cols]
		at = cols[names.index('POSITION')].astype(np.float64) @ world[:3, :3].T + world[:3, 3]
		tris = g.accessor(j, binb, prim['indices']).reshape(-1, 3).astype(np.int64)
		low, high = at[tris].min(1), at[tris].max(1)
		hit = ((high > box[0]) & (low < box[1])).all(1)
		if not hit.any():
			continue
		wide = np.hstack([at] + [c.astype(np.float64) for c in cols])
		fresh = []
		for tri in tris[hit]:
			poly = wide[tri]
			for axis in range(3):
				for sign, limit in ((1.0, box[0][axis]), (-1.0, box[1][axis])):
					if len(poly) < 3:
						break
					inside, outside = clip(poly, axis, sign, limit)
					fresh += [np.stack([outside[0], outside[k], outside[k + 1]]) for k in range(1, len(outside) - 1)]
					poly = np.array(inside).reshape(-1, wide.shape[1])
			gone += len(poly) >= 3
		fresh = np.concatenate(fresh) if fresh else np.zeros((0, wide.shape[1]))
		first = 3
		for name, col in zip(names, cols):
			part = fresh[:, first:first + col.shape[1]]
			first += col.shape[1]
			if name in ('NORMAL', 'TANGENT'):
				part = part.copy()
				part[:, :3] /= np.maximum(np.linalg.norm(part[:, :3], axis=1, keepdims=True), 1e-9)
			if col.dtype.kind in 'ui':
				part = np.rint(part)
			joined = np.vstack([col, part.astype(col.dtype)])
			while len(binb) % 4:
				binb.append(0)
			data = np.ascontiguousarray(joined).tobytes()
			j['bufferViews'].append({'buffer': 0, 'byteOffset': len(binb), 'byteLength': len(data), 'target': 34962})
			binb += data
			a = {k: v for k, v in j['accessors'][prim['attributes'][name]].items() if k in ('componentType', 'type', 'normalized')}
			a.update(bufferView=len(j['bufferViews']) - 1, count=len(joined))
			if name == 'POSITION':
				a.update(min=joined.min(0).tolist(), max=joined.max(0).tolist())
			j['accessors'].append(a)
			prim['attributes'][name] = len(j['accessors']) - 1
		added = np.arange(len(fresh)).reshape(-1, 3) + len(at)
		prim['indices'] = indices(j, binb, np.vstack([tris[~hit], added]))
	return gone


def clip(poly, axis, sign, limit):
	"""[poly] split by one plane: the part on the box's side and the part outside it."""
	d = sign * (poly[:, axis] - limit)
	inside, outside = [], []
	for k in range(len(poly)):
		n = (k + 1) % len(poly)
		(inside if d[k] >= 0 else outside).append(poly[k])
		if (d[k] >= 0) != (d[n] >= 0):
			cross = poly[k] + (poly[n] - poly[k]) * (d[k] / (d[k] - d[n]))
			inside.append(cross)
			outside.append(cross)
	return inside, outside


def build_carrier(j, binb, spec):
	"""The well behind a cut port and the carrier that fills it, its outer side at x = `face`; returns the carrier's primitives."""
	(_, y0, z0), (_, y1, z1) = spec['port']
	face, cy, cz, high, long = spec['face'], (y0 + y1) / 2, (z0 + z1) / 2, y1 - y0, z1 - z0
	deep = face - 0.0115
	if not spec.get('open'):
		well = g.Parts(j, binb)
		well.box('part_black', (deep, cy, cz), (0.001, high + 0.012, long + 0.024))
		for y in (y0 - 0.0012, y1 + 0.0012):
			well.box('part_black', ((deep + face) / 2, y, cz), (face - deep, 0.0006, long + 0.006))
		well.finish('well')
	bolt = g.Parts(j, binb)
	# a round carrier, as a real one is: its side catches the light in a band, and two turned grooves and the extractor break it
	r = high / 2 + 0.0008
	mid = face - r
	long += 0.004
	cuts = [-long / 2, -long * 0.06, -long * 0.06 + 0.002, long * 0.34, long * 0.34 + 0.002, long / 2]
	for k in range(5):
		size = r if k % 2 == 0 else r - 0.0012
		bolt.cyl('part_bolt', (mid, cy, cz + (cuts[k] + cuts[k + 1]) / 2), size, size, cuts[k + 1] - cuts[k], seg=40)
	bolt.box('part_black', (face - 0.0009, cy, cz - long * 0.29), (0.0020, high * 0.34, long * 0.36))
	bolt.box('part_steel', (face - 0.0007, cy, cz - long * 0.30), (0.0020, high * 0.20, long * 0.32))
	if 'knob' in spec:
		out, z = spec['knob']
		bolt.box('part_bolt', ((mid + out) / 2, cy, z), (out - mid, 0.0055, 0.0085))
		bolt.cyl('part_bolt', (out, cy, z), 0.0042, 0.0050, 0.009, axis='x', seg=24)
	first = len(j['nodes'])
	bolt.finish('bolt')
	made = j['nodes'][first:]
	del j['nodes'][first:]
	roots = j['scenes'][j.get('scene', 0)]['nodes']
	roots[:] = [n for n in roots if n < first]
	return [p for n in made for p in j['meshes'][n['mesh']]['primitives']]


def take_shells(j, binb, body, boxes):
	"""The primitives made of every loose shell of [body] that lies whole inside one of [boxes]; they leave the body."""
	world = g.node_world(j, body)
	moved = []
	for prim in j['meshes'][j['nodes'][body]['mesh']]['primitives']:
		points = g.accessor(j, binb, prim['attributes']['POSITION']).astype(np.float64)
		at = points @ world[:3, :3].T + world[:3, 3]
		tris = g.accessor(j, binb, prim['indices']).reshape(-1, 3).astype(np.int64)
		shell = shells(points, tris.reshape(-1))
		take = np.zeros(len(tris), bool)
		for s in np.unique(shell):
			v = at[tris[shell == s].reshape(-1)]
			if any((v.min(0) >= lo).all() and (v.max(0) <= hi).all() for lo, hi in boxes):
				take |= shell == s
		if not take.any():
			continue
		assert not take.all(), 'the whole primitive is one part'
		moved.append(used_vertices(j, binb, prim, tris[take]))
		prim['indices'] = indices(j, binb, tris[~take])
	assert moved, 'no shell lies inside the boxes'
	return moved


def add_node(j, name, prims, like=None):
	"""A node [name] of [prims], beside node [like] and with its transform; at the scene's root without one."""
	j['meshes'].append({'name': name, 'primitives': prims})
	node = {} if like is None else {k: v for k, v in j['nodes'][like].items() if k not in ('name', 'mesh', 'children')}
	node.update(name=name, mesh=len(j['meshes']) - 1)
	j['nodes'].append(node)
	parent = next((n for n in j['nodes'] if like is not None and like in n.get('children', [])), None)
	(parent['children'] if parent else j['scenes'][j.get('scene', 0)]['nodes']).append(len(j['nodes']) - 1)


def split(name, spec):
	path = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', name + '.glb')
	j, binb = g.read_glb(path)
	if any(n.get('name') == 'bolt' for n in j['nodes']):
		return print(name + ': bolt already split')
	body = next(i for i, n in enumerate(j['nodes']) if n.get('name') == 'body')
	bolt = take_shells(j, binb, body, spec['boxes']) if 'boxes' in spec else []
	if 'charging_handle' in spec:
		add_node(j, 'charging_handle', take_shells(j, binb, body, spec['charging_handle']), body)
	if bolt:
		add_node(j, 'bolt', bolt, body)
	if 'port' in spec:
		assert spec.get('open') or cut_port(j, binb, body, spec['port']), name + ': no skin at the port'
		built = build_carrier(j, binb, spec)
		add_node(j, 'bolt_carrier' if bolt else 'bolt', built)
		if bolt:
			# one moving node: the carrier hangs under the bolt the model had (which has no turn or scale of its own)
			carrier = len(j['nodes']) - 1
			at = next(i for i, n in enumerate(j['nodes']) if n.get('name') == 'bolt')
			assert np.allclose(g.node_world(j, at), np.eye(4), atol=1e-6), name + ': the bolt is not in the model frame'
			j['scenes'][j.get('scene', 0)]['nodes'].remove(carrier)
			j['nodes'][at]['children'] = [carrier]
	if spec.get('well') is not None:
		parts = g.Parts(j, binb)
		parts.box('part_black', *spec['well'])
		parts.finish('well')
	binb = g.compact(j, binb)
	g.write_glb(path, j, binb)
	print(name + ': bolt', 'split' if bolt else 'built')


for gun in sys.argv[1:] or BOLTS:
	split(gun, BOLTS[gun])
