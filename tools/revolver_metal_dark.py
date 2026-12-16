"""Revolver: bake the metal's darkening into the albedo so the view tint can stay near 1 and the walnut grips keep their colour.
The view tint 0.38 that tamed the bright steel also turned the walnut grips black (FC judge, revolver D3). Outside the grip-panel mask
the base colour is multiplied by METAL; the view tint then goes to TINT = 0.38 / METAL. asset.extras.aw_r16_metal marks it done.
Usage: python3 -I tools/revolver_metal_dark.py   (PIL + numpy, after revolver_grip_wood.py)"""
import io
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402
from revolver_grip_wood import PATH, panel_mask  # noqa: E402

METAL = float(os.environ.get('REVOLVER_METAL', '0.55'))


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_r16_metal_' + str(METAL)):
        print('already done')
        return
    mat = j['materials'][0]['pbrMetallicRoughness']
    bi = j['textures'][mat['baseColorTexture']['index']]['source']
    mask, _ = panel_mask(j, b)
    v = j['bufferViews'][j['images'][bi]['bufferView']]
    o = v.get('byteOffset', 0)
    im = Image.open(io.BytesIO(bytes(b[o:o + v['byteLength']]))).convert('RGB')
    m = np.array(mask, np.float32)[..., None] / 255.0
    base = np.array(im, np.float32) / 255.0
    out = base * (1 - m) * METAL + base * m
    buf = io.BytesIO()
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(buf, 'JPEG', quality=92)
    while len(b) % 4:
        b.append(0)
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': buf.tell()})
    b.extend(buf.getvalue())
    j['images'][bi]['bufferView'] = len(j['bufferViews']) - 1
    ex['aw_r16_metal_' + str(METAL)] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH)


if __name__ == '__main__':
    main()
