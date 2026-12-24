"""Gives the bullpup the normal and metal-roughness maps its source never had (four base colours alone, so it drew as matte
card and took no finish or detail): python3 -I tools/bullpup_maps.py <folder of 01_n.png .. 04_n.png> [in.glb out.glb]
The normals are DeepBump's (github.com/HugoTini/DeepBump, `color_to_normals` on each base colour), with everything wider than
BLUR texels taken out: only seams, screws and rails stay, no invented bulges. Roughness is read off the paint: worn, lighter
texels are smoother than their surroundings. Metal is the neutral grey paint, not the tan polymer."""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_parts import read_glb, write_glb  # noqa: E402

BLUR = 24
STRENGTH = 0.8


def blurred(a, radius):
    img = Image.fromarray(np.clip(a * 127.5 + 127.5, 0, 255).astype(np.uint8))
    return (np.asarray(img.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) - 127.5) / 127.5


def normal_map(path):
    n = np.asarray(Image.open(path).convert('RGB')).astype(np.float32) / 127.5 - 1.0
    x, y = ((n[..., c] - blurred(n[..., c], BLUR)) * STRENGTH for c in (0, 1))
    z = np.sqrt(np.clip(1.0 - x * x - y * y, 0.05, 1.0))
    return Image.fromarray(np.clip(np.stack([x, y, z], -1) * 127.5 + 127.5, 0, 255).astype(np.uint8))


def metal_rough(base):
    rgb = np.asarray(base).astype(np.float32) / 255.0
    luma = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    worn = luma * 2.0 - 1.0 - blurred(luma * 2.0 - 1.0, 32)
    rough = np.clip(0.72 - worn * 1.2, 0.35, 0.95)
    warm = (rgb.max(-1) - rgb.min(-1)) / np.maximum(rgb.max(-1), 0.04)
    metal = np.clip(1.0 - (warm - 0.12) / 0.1, 0.0, 1.0)
    return Image.fromarray((np.stack([np.ones_like(rough), rough, metal], -1) * 255).astype(np.uint8))


def main(folder, src, out):
    j, binb = read_glb(src)

    def add(img, name, quality):
        buf = io.BytesIO()
        img.save(buf, 'JPEG', quality=quality, subsampling=0)
        while len(binb) % 4:
            binb.append(0)
        j['bufferViews'].append({'buffer': 0, 'byteOffset': len(binb), 'byteLength': buf.tell()})
        binb.extend(buf.getvalue())
        j['images'].append({'bufferView': len(j['bufferViews']) - 1, 'mimeType': 'image/jpeg', 'name': name})
        j['textures'].append({'sampler': 0, 'source': len(j['images']) - 1})
        return {'index': len(j['textures']) - 1}

    for m in j['materials']:
        if 'normalTexture' in m:
            sys.exit('%s already has a normal map' % m['name'])
        pbr = m['pbrMetallicRoughness']
        if 'baseColorTexture' not in pbr:  # the added iron sights: a plain colour
            continue
        view = j['bufferViews'][j['images'][j['textures'][pbr['baseColorTexture']['index']]['source']]['bufferView']]
        start = view.get('byteOffset', 0)
        base = Image.open(io.BytesIO(bytes(binb[start:start + view['byteLength']]))).convert('RGB')
        normal = normal_map(os.path.join(folder, m['name'][:2] + '_n.png'))
        m['normalTexture'] = add(normal, m['name'] + '_normal', 85)
        pbr['metallicRoughnessTexture'] = add(metal_rough(base.resize((1024, 1024), Image.LANCZOS)), m['name'] + '_metallicRoughness', 88)
        pbr['metallicFactor'] = pbr['roughnessFactor'] = 1.0
        print(m['name'], base.size, normal.size)
    write_glb(out, j, binb)


if __name__ == '__main__':
    model = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../addons/fc_weapons/assets/models/bullpup.glb')
    main(sys.argv[1], *(sys.argv[2:4] if len(sys.argv) > 3 else (model, model)))
