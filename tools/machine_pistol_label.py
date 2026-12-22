"""Machine pistol: the receiver's serial label is neon green and glows beside a dark gun. Its texels become a worn pale grey plate with
the lettering kept; asset.extras.aw_label_grey marks it done.
Usage: python3 tools/machine_pistol_label.py [glb]   (PIL + numpy)"""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'machine_pistol.glb')
IMAGE = 'pm_9_main_baseColor'
GREEN_LEAST = 0.15
PLATE = np.array([0.36, 0.355, 0.335], np.float32)


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_label_grey'):
        print('already done')
        return
    image = next(i for i in j['images'] if i.get('name') == IMAGE)
    v = j['bufferViews'][image['bufferView']]
    o = v.get('byteOffset', 0)
    base = Image.open(io.BytesIO(bytes(b[o:o + v['byteLength']]))).convert('RGB')
    c = np.asarray(base, np.float32) / 255.0
    green = c[..., 1] - c[..., 0] > GREEN_LEAST
    if not green.any():
        sys.exit('no green label found')
    near = Image.fromarray((green * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.GaussianBlur(1.0))
    m = np.asarray(near, np.float32)[..., None] / 255.0
    level = np.clip(c[..., 1:2] / np.percentile(c[..., 1][green], 80), 0.0, 1.0)
    out = c * (1 - m) + PLATE * level * m
    print('label texels %d, mean %s -> %s' % (green.sum(), c[green].mean(0).round(3), out[green].mean(0).round(3)))
    buf = io.BytesIO()
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(buf, 'JPEG', quality=92)
    while len(b) % 4:
        b.append(0)
    j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': buf.tell()})
    b.extend(buf.getvalue())
    image['bufferView'] = len(j['bufferViews']) - 1
    image['mimeType'] = 'image/jpeg'
    ex['aw_label_grey'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    with open('%s_%s.jpg' % (os.path.splitext(PATH)[0], IMAGE), 'wb') as f:
        f.write(buf.getvalue())
    print('written', PATH)


if __name__ == '__main__':
    main()
