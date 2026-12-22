"""Revolver grip panels: a walnut wood finish in place of the baked saint-on-pink-plastic, in place on revolver.glb.
The two grip-panel UV islands (body triangles on the grip, facing +-x) are rasterised into a mask; inside it the base colour becomes
procedural walnut (grain streaks along the grip, darker pores, a faint satin) and the metallic-roughness map becomes non-metal, rough 0.55.
That map's red channel is also the model's occlusion, so the panels are written fully open there: at 0 no ambient light reaches the wood
and it draws black. asset.extras.aw_r22_open marks it done, so a second run does nothing.
Usage: python3 -I tools/revolver_grip_wood.py   (PIL + numpy)"""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.environ.get("REVOLVER_GLB") or os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'revolver.glb')
SIZE = 2048


def panel_mask(j, b):
    nd = next(n for n in j['nodes'] if n.get('name') == 'body')
    pr = j['meshes'][nd['mesh']]['primitives'][0]
    at = pr['attributes']
    P = g.accessor(j, b, at['POSITION']).astype(float)
    N = g.accessor(j, b, at['NORMAL']).astype(float)
    U = g.accessor(j, b, at['TEXCOORD_0']).astype(float)
    idx = g.accessor(j, b, pr['indices']).reshape(-1, 3).astype(np.int64)
    uc, pc, nc = U[idx].mean(1), P[idx].mean(1), N[idx].mean(1)
    pick = ((uc[:, 0] > .215) & (uc[:, 0] < .586) & (uc[:, 1] > .254) & (uc[:, 1] < .645)
            & (pc[:, 1] < 0.012) & (pc[:, 2] > -0.03) & (np.abs(nc[:, 0]) > 0.25))
    mask = Image.new('L', (SIZE, SIZE), 0)
    d = ImageDraw.Draw(mask)
    for tri in idx[pick]:
        d.polygon([(float(U[k][0]) * SIZE, float(U[k][1]) * SIZE) for k in tri], fill=255)
    return mask.filter(ImageFilter.MaxFilter(9)), int(pick.sum())


def walnut(rng):
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = np.zeros((SIZE, SIZE), np.float32)
    for f, a in ((0.004, 14.0), (0.011, 5.0), (0.03, 1.6)):
        ph = rng.uniform(0, 6.28, 2)
        warp += a * np.sin(x * f * 2 + ph[0]) * np.cos(y * f * 0.35 + ph[1])
    ring = 0.5 + 0.5 * np.sin((x + warp) * 0.085)
    fine = 0.5 + 0.5 * np.sin((x + warp * 1.6) * 0.42 + rng.uniform(0, 6.28))
    pores = (rng.random((SIZE // 4, SIZE // 4)) > 0.93).astype(np.float32)
    pores = np.array(Image.fromarray((pores * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BILINEAR), np.float32) / 255.0
    pores = np.array(Image.fromarray((pores * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255.0
    t = 0.55 * ring + 0.25 * fine
    light, dark = np.array([0.32, 0.211, 0.133]), np.array([0.18, 0.112, 0.068])
    rgb = dark[None, None, :] + (light - dark)[None, None, :] * t[..., None]
    rgb *= (1.0 - 0.45 * pores)[..., None]
    return np.clip(rgb, 0, 1)


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if ex.get('aw_r22_open'):
        print('already done')
        return
    mat = j['materials'][0]['pbrMetallicRoughness']
    img_of = lambda t: j['textures'][t['index']]['source']  # noqa: E731
    base_i, mr_i = img_of(mat['baseColorTexture']), img_of(mat['metallicRoughnessTexture'])
    mask, n = panel_mask(j, b)
    print('grip panel triangles', n, 'mask px', int((np.array(mask) > 0).sum()))

    def load(i):
        v = j['bufferViews'][j['images'][i]['bufferView']]
        o = v.get('byteOffset', 0)
        return Image.open(io.BytesIO(bytes(b[o:o + v['byteLength']]))).convert('RGB')

    def store(i, im):
        buf = io.BytesIO()
        im.save(buf, 'JPEG', quality=92)
        while len(b) % 4:
            b.append(0)
        j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': buf.tell()})
        b.extend(buf.getvalue())
        j['images'][i]['bufferView'] = len(j['bufferViews']) - 1

    m = np.array(mask, np.float32)[..., None] / 255.0
    if not ex.get('aw_r21_wood'):
        base = np.array(load(base_i), np.float32) / 255.0
        wood = walnut(np.random.default_rng(15))
        store(base_i, Image.fromarray((np.clip(base * (1 - m) + wood * m, 0, 1) * 255).astype(np.uint8)))
    mr = np.array(load(mr_i), np.float32) / 255.0
    panel = np.zeros_like(mr)
    panel[..., 0], panel[..., 1] = 1.0, 0.55      # occlusion (R) open, roughness (G), no metal (B)
    store(mr_i, Image.fromarray((np.clip(mr * (1 - m) + panel * m, 0, 1) * 255).astype(np.uint8)))
    ex['aw_r15_wood'] = ex['aw_r21_wood'] = ex['aw_r22_open'] = True
    g.write_glb(PATH, j, g.compact(j, b))
    print('written', PATH)


if __name__ == "__main__":
    main()
