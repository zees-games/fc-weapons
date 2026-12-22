"""Rocket launcher: warm the bare steel's albedo. Dark neutral steel under a blue sky draws navy, and the one material also covers the
walnut, so a tint cannot part them. Neutral, metallic texels are multiplied by WARM in linear light, and the navy painted bands on the
warhead turn rubber black; asset.extras.aw_steel_warm marks it done. Bare white texels (island rims, worn edges) are
then dulled to steel grey: on the dark tube they drew white slivers. asset.extras.aw_chips_dull marks that.
Usage: python3 tools/launcher_steel_warm.py [glb]   (PIL + numpy)"""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'rocket_launcher.glb')
WARM = np.array([1.25, 1.08, 0.76], np.float32)
CHROMA_MOST = 0.06
METAL_LEAST = 0.5
NAVY_LEAST = 0.05
CHIP_LEAST = 0.45
CHIP_CHROMA = 0.12
CHIP_TONE = np.array([0.24, 0.24, 0.23], np.float32)


def warm(c, metal):
    steel = (metal > METAL_LEAST) & (c.max(-1) - c.min(-1) < CHROMA_MOST)
    soft = Image.fromarray((steel * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))
    m = np.asarray(soft, np.float32)[..., None] / 255.0
    out = c * (1 - m) + c * WARM ** (1 / 2.2) * m
    navy = np.asarray(Image.fromarray(((c[..., 2] - c[..., 0] > NAVY_LEAST) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)), np.float32)[..., None] / 255.0
    dark = np.minimum(c.mean(-1, keepdims=True), 0.12) * np.array([1.05, 1.0, 0.92], np.float32)
    out = out * (1 - navy) + dark * navy
    print('navy share %.4f' % (navy.mean()))
    print('steel share %.3f, mean %s -> %s' % (steel.mean(), c[steel].mean(0).round(3), out[steel].mean(0).round(3)))
    return out


def dull_chips(c):
    chips = (c.min(-1) > CHIP_LEAST) & (c.max(-1) - c.min(-1) < CHIP_CHROMA)
    grown = Image.fromarray((chips * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.0))
    m = np.asarray(grown, np.float32)[..., None] / 255.0
    print('chip share %.4f' % chips.mean())
    return c * (1 - m) + np.minimum(c, CHIP_TONE) * m


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_steel_warm') and ex.get('aw_chips_dull'):
        print('already done')
        return
    mat = j['materials'][0]['pbrMetallicRoughness']

    def image(key):
        index = j['textures'][mat[key]['index']]['source']
        v = j['bufferViews'][j['images'][index]['bufferView']]
        o = v.get('byteOffset', 0)
        return index, Image.open(io.BytesIO(bytes(b[o:o + v['byteLength']]))).convert('RGB')

    bi, base = image('baseColorTexture')
    metal = np.asarray(image('metallicRoughnessTexture')[1].resize(base.size), np.float32)[..., 2] / 255.0
    c = np.asarray(base, np.float32) / 255.0
    out = c if ex.get('aw_steel_warm') else warm(c, metal)
    out = dull_chips(out)
    buf = io.BytesIO()
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(buf, 'JPEG', quality=92)
    while len(b) % 4:
        b.append(0)
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': buf.tell()})
    b.extend(buf.getvalue())
    j['images'][bi]['bufferView'] = len(j['bufferViews']) - 1
    ex['aw_steel_warm'] = ex['aw_chips_dull'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH)


if __name__ == '__main__':
    main()
