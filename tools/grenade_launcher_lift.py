"""Grenade launcher: lift the near-black texels of the albedo. The stock and rails sat at a quarter of the receiver's tone, so a tint
that lit them turned the receiver white, and one that suited the receiver left a black slab. Texels under PIVOT are raised along a
curve (black and PIVOT stay, so the receiver, the brass and the bores keep theirs); asset.extras.aw_lift marks it done.
Usage: python3 tools/grenade_launcher_lift.py [glb]   (PIL + numpy)"""
import io
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'grenade_launcher.glb')
PIVOT = 62.0 / 255.0
CURVE = 0.5


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_lift'):
        print('already done')
        return
    albedo = next(m['pbrMetallicRoughness']['baseColorTexture'] for m in j['materials'] if 'baseColorTexture' in m.get('pbrMetallicRoughness', {}))
    index = j['textures'][albedo['index']]['source']
    v = j['bufferViews'][j['images'][index]['bufferView']]
    o = v.get('byteOffset', 0)
    c = np.asarray(Image.open(io.BytesIO(bytes(b[o:o + v['byteLength']]))).convert('RGB'), np.float32) / 255.0
    tone = np.maximum(c.max(-1, keepdims=True), 1e-4)
    out = c * np.where(tone < PIVOT, (tone / PIVOT) ** (CURVE - 1.0), 1.0).clip(1.0, 2.2)
    print('mean %.3f -> %.3f' % (c.mean(), out.mean()))
    buf = io.BytesIO()
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(buf, 'JPEG', quality=92)
    while len(b) % 4:
        b.append(0)
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': buf.tell()})
    b.extend(buf.getvalue())
    j['images'][index]['bufferView'] = len(j['bufferViews']) - 1
    ex['aw_lift'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH)


if __name__ == '__main__':
    main()
