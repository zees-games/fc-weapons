"""Sniper stock: one even walnut in place of the red and orange laminate, in place on sniper_ph.glb.
The wood is found by hue (saturated red to orange) and closed over its dark rings; inside it the ring contrast is cut to STRENGTH and
the colour comes from a walnut ramp, so grain and scratches stay. The steel on the same sheet is not touched.
The glass material no mesh uses, and its 7 MB image, are dropped. asset.extras.aw_walnut_stock marks it done.
Usage: python3 tools/sniper_stock_walnut.py [preview.jpg]   (PIL + numpy)"""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.environ.get("SNIPER_GLB") or os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'sniper_ph.glb')
WOOD = 'bolt_action_rifle_7_62'
STRENGTH = 0.42
DARK, LIGHT = np.array([50.0, 35.0, 25.0]), np.array([140.0, 105.0, 76.0])


def wood_mask(rgb):
    hi, lo = rgb.max(2), rgb.min(2)
    sat = (hi - lo) / np.maximum(hi, 1.0)
    hue = 60.0 * (rgb[..., 1] - rgb[..., 2]) / np.maximum(hi - lo, 1.0)
    wood = (rgb[..., 0] >= hi) & (hue < 35.0) & (hue > -12.0) & (sat > 0.42) & (hi > 26.0)
    im = Image.fromarray((wood * 255).astype(np.uint8))
    im = im.filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(7))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(1.0)), np.float32)[..., None] / 255.0


def walnut(rgb, mask):
    """Sheet areas that are dark as a whole (blued parts with a red cast) only lose their colour; the lit wood takes the ramp."""
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    soft = np.asarray(Image.fromarray(np.clip(lum, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(24)), np.float32)
    lit = np.clip((soft - 42.0) / 14.0, 0.0, 1.0)[..., None]
    mid = float(np.median(lum[mask[..., 0] > 0.9]))
    tone = 0.5 + (lum - mid) / 150.0 * STRENGTH * 2.0
    wood = DARK + (LIGHT - DARK) * np.clip(tone, 0.0, 1.25)[..., None]
    grey = lum[..., None] + (rgb - lum[..., None]) * 0.25
    return rgb * (1.0 - mask) + (wood * lit + grey * (1.0 - lit)) * mask


def drop_unused(j):
    """Materials no mesh uses go; compact() then drops their textures and images."""
    used = sorted({p['material'] for m in j['meshes'] for p in m['primitives'] if 'material' in p})
    for m in j['meshes']:
        for p in m['primitives']:
            if 'material' in p:
                p['material'] = used.index(p['material'])
    j['materials'] = [j['materials'][i] for i in used]


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_walnut_stock'):
        print('already done')
        return
    mat = next(m for m in j['materials'] if m['name'] == WOOD)
    image = j['images'][j['textures'][mat['pbrMetallicRoughness']['baseColorTexture']['index']]['source']]
    v = j['bufferViews'][image['bufferView']]
    o = v.get('byteOffset', 0)
    rgb = np.asarray(Image.open(io.BytesIO(bytes(b[o:o + v['byteLength']]))).convert('RGB'), np.float32)
    mask = wood_mask(rgb)
    out = Image.fromarray(np.clip(walnut(rgb, mask), 0, 255).astype(np.uint8))
    buf = io.BytesIO()
    out.save(buf, 'JPEG', quality=92)
    while len(b) % 4:
        b.append(0)
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': buf.tell()})
    b.extend(buf.getvalue())
    image['bufferView'] = len(j['bufferViews']) - 1
    drop_unused(j)
    ex['aw_walnut_stock'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('wood share', round(float(mask.mean()), 3), 'size', out.size, 'bytes', os.path.getsize(PATH))
    if len(sys.argv) > 1:
        out.resize((900, 900)).save(sys.argv[1], quality=88)


if __name__ == "__main__":
    main()
