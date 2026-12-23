#!/usr/bin/env python3
"""Merges a weapon GLB's static one-part nodes into one mesh per material, so a model of dozens of parts draws in a few calls.
Triangles, normals, UVs and textures are unchanged: vertex data is concatenated, never re-welded or decimated.
Nodes the game finds by name stay as they are (KEEP: a grenade's pin parts, a sight's glass and reticle).
  python3 -I tools/merge_static.py addons/fc_weapons/assets/models/flash_grenade.glb ...
  python3 -I tools/merge_static.py --grenades     (flash, incendiary and sticky)
Run it last: after a rebake with tools/build_thrown_melee.py and after tools/grenade_depatch.py, which reads the `body` part.
A second run changes nothing. Needs numpy. Attachments need no run: AwModelCache.instantiate_merged merges them on load."""
import fnmatch
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_parts import read_glb, write_glb  # noqa: E402

MODELS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'addons', 'fc_weapons', 'assets', 'models')
GRENADES = ('flash_grenade', 'incendiary_grenade', 'frag_grenade_alt')
# view/aw_grenade_pin.gd PARTS and art/aw_model_cache.gd KEEP_SEPARATE; `body`: the selftest paint check and grenade_depatch.py.
KEEP = ('body', 'pin', 'pin_leg_a', 'pin_leg_b', 'pin_eye', 'pull_ring', '*_glass', 'reticle*', 'scope_*')
TYPES = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}
SIZES = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}
PLAIN_NODE = {'mesh', 'name'}


def view_bytes(j, binb, i):
    v = j['bufferViews'][i]
    at = v.get('byteOffset', 0)
    return bytes(binb[at:at + v['byteLength']])


def values(j, binb, i):
    a = j['accessors'][i]
    v = j['bufferViews'][a['bufferView']]
    t, k = TYPES[a['componentType']], SIZES[a['type']]
    off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
    step = v.get('byteStride') or k * np.dtype(t).itemsize
    return np.stack([np.frombuffer(binb, t, k, off + r * step) for r in range(a['count'])]).copy()


def mergeable(j, node):
    """A root mesh node with no transform, children or name the game looks up."""
    if set(node) - PLAIN_NODE or 'mesh' not in node:
        return False
    if any(fnmatch.fnmatchcase(node.get('name', ''), p) for p in KEEP):
        return False
    return all('targets' not in p and p.get('mode', 4) == 4 and 'indices' in p for p in j['meshes'][node['mesh']]['primitives'])


def merge(path):
    j, binb = read_glb(path)
    if j.get('skins') or j.get('animations') or any(n.get('children') for n in j['nodes']):
        sys.exit('%s: has skins, animations or a node tree; not merged' % path)
    groups, kept = {}, []
    for node in j['nodes']:
        if not mergeable(j, node):
            kept.append(node)
            continue
        for p in j['meshes'][node['mesh']]['primitives']:
            groups.setdefault((p['material'], tuple(sorted(p['attributes']))), []).append(p)
    if all(len(g) == 1 for g in groups.values()):
        print('%s: nothing to merge' % os.path.basename(path))
        return

    views, accessors, meshes, nodes = [], [], [], []
    out = bytearray()

    def add_view(data, target=None):
        while len(out) % 4:
            out.append(0)
        v = {'buffer': 0, 'byteOffset': len(out), 'byteLength': len(data)}
        if target:
            v['target'] = target
        out.extend(data)
        views.append(v)
        return len(views) - 1

    def add_accessor(arr, kind, bounds=False, target=34962):
        comp = next(c for c, t in TYPES.items() if t == arr.dtype)
        a = {'bufferView': add_view(arr.tobytes(), target), 'componentType': comp, 'count': len(arr), 'type': kind}
        if bounds:
            a['min'], a['max'] = arr.min(0).tolist(), arr.max(0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    def add_node(name, prims):
        built = []
        for material, parts in prims:
            attributes = {}
            for key in sorted(parts[0]['attributes']):
                source = [values(j, binb, p['attributes'][key]) for p in parts]
                kind = j['accessors'][parts[0]['attributes'][key]]['type']
                attributes[key] = add_accessor(np.concatenate(source), kind, key == 'POSITION')
            indices, base = [], 0
            for p in parts:
                indices.append(values(j, binb, p['indices']).ravel().astype(np.uint32) + base)
                base += j['accessors'][p['attributes']['POSITION']]['count']
            index = np.concatenate(indices)
            if base <= 65535:
                index = index.astype(np.uint16)
            built.append({'attributes': attributes, 'indices': add_accessor(index, 'SCALAR', target=34963), 'material': material})
        meshes.append({'name': name, 'primitives': built})
        nodes.append({'mesh': len(meshes) - 1, 'name': name})

    for (material, _), parts in groups.items():
        add_node('static_%d' % len(nodes), [(material, parts)])
    for node in kept:
        primitives = j['meshes'][node['mesh']]['primitives']
        add_node(node['name'], [(p['material'], [p]) for p in primitives])
        nodes[-1].update({k: v for k, v in node.items() if k not in ('mesh', 'name')})
    for image in j.get('images', []):
        if 'bufferView' in image:
            image['bufferView'] = add_view(view_bytes(j, binb, image['bufferView']))

    before = len(j['nodes'])
    j['bufferViews'], j['accessors'], j['meshes'], j['nodes'] = views, accessors, meshes, nodes
    j['scenes'] = [{'nodes': list(range(len(nodes)))}]
    j['scene'] = 0
    write_glb(path, j, out)
    print('%s: %d nodes -> %d' % (os.path.basename(path), before, len(nodes)))


if __name__ == '__main__':
    paths = sys.argv[1:]
    if paths == ['--grenades']:
        paths = [os.path.join(MODELS, '%s.glb' % n) for n in GRENADES]
    if not paths:
        sys.exit(__doc__)
    for p in paths:
        merge(p)
