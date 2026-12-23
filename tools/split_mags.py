"""Makes a gun's own magazine its own node `magazine` (the row's `mag_node`), so a reload takes out the textured magazine
instead of a built stand-in or a box carved through the stock. The source draws each with a material of its own, so the body's
primitive of that material moves to a new mesh; no vertex, UV or texture changes. A second run does nothing. Run the bullpup's
after tools/build_sf_rifles.py. Usage: python3 -I tools/split_mags.py"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

# model -> the material its magazine is drawn with
MAGAZINES = {'bullpup': '03___Default', 'marksman': 'magazine'}


def split(name, material):
	PATH = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', name + '.glb')
	j, binb = g.read_glb(PATH)
	if any(n.get('name') == 'magazine' for n in j['nodes']):
		return print(name + ': magazine already split')
	body = next(i for i, n in enumerate(j['nodes']) if n.get('name') == 'body')
	prims = j['meshes'][j['nodes'][body]['mesh']]['primitives']
	mag = [p for p in prims if j['materials'][p['material']]['name'] == material]
	assert mag and len(mag) < len(prims), 'the body no longer holds the magazine as material ' + material
	prims[:] = [p for p in prims if p not in mag]
	j['meshes'].append({'name': 'magazine', 'primitives': mag})
	node = {k: v for k, v in j['nodes'][body].items() if k not in ('name', 'mesh')}
	node.update(name='magazine', mesh=len(j['meshes']) - 1)
	j['nodes'].append(node)
	new = len(j['nodes']) - 1
	parent = next((n for n in j['nodes'] if body in n.get('children', [])), None)
	(parent['children'] if parent else j['scenes'][j.get('scene', 0)]['nodes']).append(new)
	g.write_glb(PATH, j, binb)
	print(name + ': magazine split,', len(mag), 'primitive')


for name, material in MAGAZINES.items():
	split(name, material)
