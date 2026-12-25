"""Makes the scope a gun is modelled with its own node `own_scope`, so a fitted optic can take its place on the rail underneath
(`replaces` in aw_attachment_sockets.gd). Not `scope`: a built housing hides a node of that name. No vertex, UV or texture changes
and a second run does nothing. Usage: python3 -I tools/split_scopes.py"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

NODE = 'own_scope'
# model -> the materials only its scope is drawn with, and for a scope sharing the gun's material the welded pieces of it that are the
# scope's: those reaching above `over` (the rail's top), and those wholly inside a `box` (min, max), metres in model space
SCOPES = {
	'marksman': {'materials': ['leupold_scope', 'leupold_scope_NONE']},
	'energy_rifle': {'materials': ['Glass'], 'pieces': 'Detals', 'over': 0.0925,
		'boxes': [((-0.030, 0.0745, -0.160), (-0.0085, 0.0965, -0.040)), ((0.010, 0.083, -0.150), (0.022, 0.093, -0.130))]},
}


def pieces(v, f):
	"""The welded piece each triangle of [f] belongs to: vertices at one place count as one."""
	_, weld = np.unique((v * 1e4).round().astype(int), axis=0, return_inverse=True)
	fw = weld.ravel()[f]
	label, edges = np.arange(fw.max() + 1), np.r_[fw[:, :2], fw[:, 1:]]
	while True:
		old = label.copy()
		low = np.minimum(label[edges[:, 0]], label[edges[:, 1]])
		np.minimum.at(label, edges[:, 0], low)
		np.minimum.at(label, edges[:, 1], low)
		label = label[label]
		if (old == label).all():
			return label[fw[:, 0]]


def is_scope(points, row):
	low, high = points.min(0), points.max(0)
	return high[1] > row['over'] or any((low >= a).all() and (high <= b).all() for a, b in row['boxes'])


def append(j, binb, array, like, bounds=False):
	while len(binb) % 4:
		binb.append(0)
	j['bufferViews'].append({'buffer': 0, 'byteOffset': len(binb), 'byteLength': array.nbytes})
	binb += array.tobytes()
	acc = {'bufferView': len(j['bufferViews']) - 1, 'componentType': like['componentType'], 'count': len(array), 'type': like['type']}
	if like.get('normalized'):
		acc['normalized'] = True
	if bounds:
		acc.update(min=array.min(0).tolist(), max=array.max(0).tolist())
	j['accessors'].append(acc)
	return len(j['accessors']) - 1


def part_of(j, binb, prim, faces):
	"""A primitive like [prim] of only [faces], with only the vertices they use."""
	used, index = np.unique(faces, return_inverse=True)
	out = dict(prim, attributes={k: append(j, binb, g.accessor(j, binb, i)[used], j['accessors'][i], k == 'POSITION') for k, i in prim['attributes'].items()})
	dtype, code = (np.uint16, 5123) if len(used) < 65535 else (np.uint32, 5125)
	out['indices'] = append(j, binb, index.ravel().astype(dtype).reshape(-1, 1), {'componentType': code, 'type': 'SCALAR'})
	return out


def drop_unused(j):
	"""Accessors nothing draws any more, so glb_parts.compact drops their data."""
	prims = [p for m in j['meshes'] for p in m['primitives']]
	used = sorted({i for p in prims for i in [*p['attributes'].values(), p['indices']]})
	place = {i: k for k, i in enumerate(used)}
	j['accessors'] = [j['accessors'][i] for i in used]
	for p in prims:
		p['attributes'] = {k: place[i] for k, i in p['attributes'].items()}
		p['indices'] = place[p['indices']]


def split(name, row):
	path = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', name + '.glb')
	j, binb = g.read_glb(path)
	if any(n.get('name') == NODE for n in j['nodes']):
		return print(name + ': scope already split')
	body = next(i for i, n in enumerate(j['nodes']) if n.get('name') == 'body')
	prims = j['meshes'][j['nodes'][body]['mesh']]['primitives']
	scope, rest = [], []
	for p in prims:
		material = j['materials'][p['material']]['name']
		if material in row['materials']:
			scope.append(p)
		elif material == row.get('pieces'):
			v = g.accessor(j, binb, p['attributes']['POSITION']).astype(float)
			f = g.accessor(j, binb, p['indices']).reshape(-1, 3).astype(int)
			label = pieces(v, f)
			mine = np.isin(label, [k for k in np.unique(label) if is_scope(v[f[label == k].ravel()], row)])
			scope.append(part_of(j, binb, p, f[mine]))
			rest.append(part_of(j, binb, p, f[~mine]))
			print(name, 'pieces:', int(mine.sum()), 'of', len(f), 'triangles')
		else:
			rest.append(p)
	assert scope and rest, name + ': nothing to split'
	prims[:] = rest
	j['meshes'].append({'name': NODE, 'primitives': scope})
	node = {k: v for k, v in j['nodes'][body].items() if k not in ('name', 'mesh', 'children')}
	node.update(name=NODE, mesh=len(j['meshes']) - 1)
	j['nodes'].append(node)
	new = len(j['nodes']) - 1
	parent = next((n for n in j['nodes'] if body in n.get('children', [])), None)
	(parent['children'] if parent else j['scenes'][j.get('scene', 0)]['nodes']).append(new)
	drop_unused(j)
	g.write_glb(path, j, g.compact(j, binb))
	print(name + ': scope split,', len(scope), 'primitives')


for name, row in SCOPES.items():
	split(name, row)
