#!/usr/bin/env python3
"""Evens the finish of five first-person guns in their own albedo, for what a tint cannot reach.
  python3 -I tools/view_finish_bake.py pistol|revolver|bullpup|derringer|m249 ...   (numpy + PIL; asset.extras.aw_view_finish marks a model done)
  python3 -I tools/view_finish_bake.py --high-m249 <unbaked 4096 base colour>
pistol: the frame and magazine were baked in chalky white clouds; their broad tone settles at the slide's, the grain and the wood stay.
revolver: the metal was baked near white, so no light left a highlight on it; it goes to blued steel, the walnut stays.
bullpup: the butt pad was a diamond mesh round a black hole; it is ribbed rubber with a steel sling socket now.
derringer: the walnut was near black, so from behind the grip was a dark ring round a grey slab; the wood reads as wood.
m249: wear was baked as pale frost over every edge and panel, which lit up mottled grey; it goes to thin edge wear on dark steel."""
import io
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import deblotch_glb as d  # noqa: E402
import glb_parts as g  # noqa: E402

MODELS = os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models')
LUMA = np.array([0.299, 0.587, 0.114], np.float32)
## Pistol: the slide's median tone, how much of a darker area's gap stays, and the wood's least saturation.
SLIDE_TONE = 0.40
SHADE_KEPT = 0.35
WOOD_SATURATION = 0.3
CLOUD = 5.0  # texels: patches wider than this are clouds, narrower ones grain
## Revolver: tone t becomes STEEL * (t / PALE) ^ CURVE, so the highlights drop most and the engraving keeps its contrast.
PALE = 0.47
STEEL = 0.34
CURVE = 1.3
## M249: the bare finish's tone, the most a worn texel may stand above it, and the saturation that marks brass (left alone).
STEEL_TONE = 0.215
STEEL_LIFT = 1.18
WEAR_MOST = 0.07
BRASS_SATURATION = 0.3
## Its walnut darkens with it, so the grip still sits under the frame.
WALNUT_KEPT = 0.85
## Bullpup: the pad (0..1 tones under the material's 1.9 tint), its ribs in metres, and the socket's middle and radii in the model's x, y.
PAD_FROM_Z = 0.3385
PAD_TONE = 0.115
RIB_PITCH = 0.0075
RIB_GROOVE = 0.0016
SOCKET = (0.0099, 0.0984)
SOCKET_TONE = 0.15
## Derringer: how much lighter the walnut goes (under the material's 0.68 tint).
WALNUT_GAIN = 1.7


def texels(gltf, binc, node_names, size, keep=None):
    """Mask of the texels the named nodes' triangles use, and each texel's model position; `keep(corners)` picks triangles."""
    w, h = size
    mask = np.zeros((h, w), bool)
    where = np.zeros((h, w, 3), np.float32)
    for i, node in enumerate(gltf['nodes']):
        if node.get('name') not in node_names or 'mesh' not in node:
            continue
        world = g.node_world(gltf, i)
        for prim in gltf['meshes'][node['mesh']]['primitives']:
            pos = np.array(d.accessor(gltf, binc, prim['attributes']['POSITION']), float)
            pos = (np.c_[pos, np.ones(len(pos))] @ world.T)[:, :3]
            uv = np.array(d.accessor(gltf, binc, prim['attributes']['TEXCOORD_0']), float)
            for t in d.accessor(gltf, binc, prim['indices']).reshape(-1, 3).astype(int):
                if keep is None or keep(pos[t]):
                    fill(mask, where, (uv[t] - np.floor(uv[t].min(0))) * (w, h) - 0.5, pos[t])
    return mask, where


def fill(mask, where, uv, corners):
    """One triangle into the mask, a texel wider than its edge so filtering reads its own value."""
    h, w = mask.shape
    lo, hi = np.floor(uv.min(0)).astype(int) - 1, np.ceil(uv.max(0)).astype(int) + 1
    x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
    (ax, ay), (bx, by), (cx, cy) = uv
    area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
    if abs(area) < 1e-9:
        return
    b = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area
    c = ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
    slack = 1.5 * max(np.hypot(bx - ax, by - ay), np.hypot(cx - ax, cy - ay), np.hypot(cx - bx, cy - by)) / abs(area)
    ok = (b >= -slack) & (c >= -slack) & (1 - b - c >= -slack)
    rows, cols = y[ok] % h, x[ok] % w
    mask[rows, cols] = True
    where[rows, cols] = (1 - b - c)[ok][:, None] * corners[0] + b[ok][:, None] * corners[1] + c[ok][:, None] * corners[2]


def image(gltf, binc, index):
    view = gltf['bufferViews'][gltf['images'][index]['bufferView']]
    start = view.get('byteOffset', 0)
    return Image.open(io.BytesIO(bytes(binc[start:start + view['byteLength']]))).convert('RGB')


def source(gltf, material, slot):
    mat = gltf['materials'][material]
    ref = mat['normalTexture'] if slot == 'normal' else mat['pbrMetallicRoughness'][slot]
    return gltf['textures'][ref['index']]['source']


def to_image(rgb):
    return Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), 'RGB')


def pistol(gltf, binc):
    index = source(gltf, 0, 'baseColorTexture')
    rgb = np.asarray(image(gltf, binc, index), np.float32) / 255.0
    used, _ = texels(gltf, binc, ('frame', 'magazine'), rgb.shape[1::-1])
    slide, _ = texels(gltf, binc, ('slide',), rgb.shape[1::-1])
    top = rgb.max(-1)
    wood = (top - rgb.min(-1)) / np.maximum(top, 1e-3) > WOOD_SATURATION
    metal = used & ~slide & ~wood
    lum = rgb @ LUMA
    weight = metal.astype(np.float32)
    broad = d.gaussian_filter(lum * weight, CLOUD) / np.maximum(d.gaussian_filter(weight, CLOUD), 1e-3)
    level = np.where(broad > SLIDE_TONE, SLIDE_TONE, SLIDE_TONE - SHADE_KEPT * (SLIDE_TONE - broad))
    chroma = np.median(rgb[slide & ~wood], 0)
    chroma /= chroma @ LUMA
    fine = np.clip(lum - broad, -0.10, 0.04)
    out = np.where(metal[..., None], (level + fine)[..., None] * chroma, rgb)
    return {index: to_image(out)}


def revolver(gltf, binc):
    import revolver_grip_wood
    index = source(gltf, 0, 'baseColorTexture')
    rgb = np.asarray(image(gltf, binc, index), np.float32) / 255.0
    grip = np.asarray(revolver_grip_wood.panel_mask(gltf, binc)[0], np.float32)[..., None] / 255.0
    lum = np.maximum(rgb @ LUMA, 1e-3)
    steel = rgb * (STEEL * (lum / PALE) ** CURVE / lum)[..., None]
    return {index: to_image(steel * (1 - grip) + rgb * grip * WALNUT_KEPT)}


def bullpup(gltf, binc):
    material = next(i for i, m in enumerate(gltf['materials']) if m['name'] == '04___Default')
    base, normal, rough = (source(gltf, material, s) for s in ('baseColorTexture', 'normal', 'metallicRoughnessTexture'))
    size = image(gltf, binc, base).size

    def in_socket(p):
        off = np.hypot(p[:, 0] - SOCKET[0], p[:, 1] - SOCKET[1])
        return p[:, 2].min() > 0.329 and off.max() < 0.0185

    pad, where = texels(gltf, binc, ('body',), size, lambda p: p[:, 2].min() > PAD_FROM_Z and not in_socket(p))
    hole, inside = texels(gltf, binc, ('body',), size, in_socket)
    grain = np.random.default_rng(7).normal(0.0, 0.006, (size[1], size[0]))
    into = np.abs((where[..., 1] / RIB_PITCH) % 1.0 - 0.5) * RIB_PITCH
    groove = np.clip(1.0 - into / RIB_GROOVE, 0, 1)
    lip = np.clip(1.0 - np.abs(into - 1.5 * RIB_GROOVE) / (0.5 * RIB_GROOVE), 0, 1)
    rubber = PAD_TONE * (1.0 - 0.35 * groove + 0.18 * lip) + grain
    off = np.hypot(inside[..., 0] - SOCKET[0], inside[..., 1] - SOCKET[1])
    ring = np.clip(1.0 - np.abs(off - 0.006) / 0.0008, 0, 1)
    steel = np.where(inside[..., 2] < 0.332, SOCKET_TONE * (1.0 - 0.4 * ring), SOCKET_TONE * 0.85) + grain
    out = {}
    for index, on_pad, on_steel in ((base, rubber, steel), (normal, (0.5, 0.5, 1.0), (0.5, 0.5, 1.0)), (rough, (1.0, 0.82, 0.0), (1.0, 0.55, 0.2))):
        img = image(gltf, binc, index)
        small = img.size != size
        rgb = np.array(img.resize(size, Image.BILINEAR) if small else img, np.float32) / 255.0
        for mask, paint in ((pad, on_pad), (hole, on_steel)):
            rgb[mask] = paint[mask][:, None] if isinstance(paint, np.ndarray) else paint
        out[index] = to_image(rgb).resize(img.size, Image.BOX) if small else to_image(rgb)
    return out


def derringer(gltf, binc):
    index = source(gltf, 0, 'baseColorTexture')
    rgb = np.asarray(image(gltf, binc, index), np.float32) / 255.0
    top = rgb.max(-1)
    wood = ((top - rgb.min(-1)) / np.maximum(top, 1e-3) > WOOD_SATURATION).astype(np.float32)
    wood = np.clip(d.gaussian_filter(wood, 1.0), 0, 1)[..., None]
    return {index: to_image(rgb * (1 + (WALNUT_GAIN - 1) * wood))}


def m249(gltf, binc):
    index = source(gltf, 0, 'baseColorTexture')
    return {index: to_image(frost(np.asarray(image(gltf, binc, index), np.float32) / 255.0))}


def frost(rgb, texel=1.0):
    """The M249's finish on its base colour; `texel` scales the blur widths, set for the 1024 map, to a larger one."""
    top = rgb.max(-1)
    brass = ((top - rgb.min(-1)) / np.maximum(top, 1e-3) > BRASS_SATURATION) & (top > STEEL_TONE)
    lum = rgb @ LUMA
    over = np.maximum(lum - STEEL_TONE, 0)
    # Only what stands out of its surroundings is an edge; a panel that was frosted all over is bare steel again.
    broad = d.gaussian_filter(over, CLOUD * texel)
    edge = np.maximum(d.gaussian_filter(over, 0.7 * texel) - broad, 0)
    worn = STEEL_TONE + WEAR_MOST * np.tanh((edge + 0.12 * broad) / WEAR_MOST)
    new = np.where(over > 0, worn, lum)
    out = rgb * (STEEL_LIFT * new / np.maximum(lum, 1e-3))[..., None]
    return np.where(brass[..., None], rgb, out)


def high_m249(unbaked):
    """The High original from the 4096 base colour that has not had the finish (git history has it): originals/ only."""
    out = os.path.join(HERE, '..', 'originals', 'fc_weapons', 'models', 'm249_m249_diy_2_1_baseColor.jpg')
    rgb = np.asarray(Image.open(unbaked).convert('RGB'), np.float32) / 255.0
    to_image(frost(rgb, rgb.shape[1] / 1024)).save(out, 'JPEG', quality=93)
    print('m249 High written', rgb.shape[1])


def main():
    if sys.argv[1] == '--high-m249':
        return high_m249(sys.argv[2])
    for name in sys.argv[1:]:
        path = os.path.normpath(os.path.join(MODELS, {'pistol': 'pistol_ph'}.get(name, name) + '.glb'))
        gltf, binc = d.read_glb(path)
        extras = gltf['asset'].setdefault('extras', {})
        if extras.get('aw_view_finish'):
            print(name, 'already done')
            continue
        new = {'pistol': pistol, 'revolver': revolver, 'bullpup': bullpup, 'derringer': derringer, 'm249': m249}[name](gltf, binc)
        extras['aw_view_finish'] = True
        d.write_images(path, gltf, binc, new)
        print(name, 'written')


if __name__ == '__main__':
    main()
