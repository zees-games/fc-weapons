"""Makes the bullpup's magazine its own node `magazine` (the row's `mag_node`), so a reload takes out the gun's own textured
magazine instead of the built stand-in. The source draws it with a material of its own (03___Default), so the body's primitive
of that material moves to a new mesh; no vertex, UV or texture changes. Run after tools/build_sf_rifles.py; a second run does
nothing. Usage: python3 -I tools/split_bullpup_mag.py"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'bullpup.glb')
MATERIAL = '03___Default'

j, binb = g.read_glb(PATH)
if any(n.get('name') == 'magazine' for n in j['nodes']):
	sys.exit(print('bullpup: magazine already split'))
body = next(i for i, n in enumerate(j['nodes']) if n.get('name') == 'body')
prims = j['meshes'][j['nodes'][body]['mesh']]['primitives']
mag = [p for p in prims if j['materials'][p['material']]['name'] == MATERIAL]
assert mag and len(mag) < len(prims), 'the body no longer holds the magazine as material ' + MATERIAL
prims[:] = [p for p in prims if p not in mag]
j['meshes'].append({'name': 'magazine', 'primitives': mag})
node = {k: v for k, v in j['nodes'][body].items() if k not in ('name', 'mesh')}
node.update(name='magazine', mesh=len(j['meshes']) - 1)
j['nodes'].append(node)
new = len(j['nodes']) - 1
parent = next((n for n in j['nodes'] if body in n.get('children', [])), None)
(parent['children'] if parent else j['scenes'][j.get('scene', 0)]['nodes']).append(new)
g.write_glb(PATH, j, binb)
print('bullpup: magazine split,', len(mag), 'primitive')
