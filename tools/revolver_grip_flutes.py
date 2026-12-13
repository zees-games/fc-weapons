"""Revolver model fixes (r14), in place on revolver.glb:
- grip: the handle below the frame is squashed along y to ~0.75x of its length (butt -0.073 -> ~-0.055 m), with a smooth ramp under the
  frame and a z blend so the trigger guard (in front of the front strap) keeps its shape. Normals follow the inverse-transpose Jacobian.
- flutes: six ball-ended grooves are cut into the cylinder's smooth front section (z -0.0675..-0.052), centred on the six shallow flats
  between the chambers. Each spanning facet is re-meshed as a barycentric grid; positions dip radially into a round groove, UVs are
  interpolated, normals are the smooth ones rotated by the groove's surface tilt.
asset.extras.aw_r14_grip / aw_r14_flutes mark each step done, so a second run does nothing.
Usage: python3 -I tools/revolver_grip_flutes.py   (pure python + numpy; own geometry)"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_parts as g  # noqa: E402

PATH = os.environ.get("REVOLVER_GLB") or os.path.join(HERE, '..', 'addons', 'fc_weapons', 'assets', 'models', 'revolver.glb')

# grip
Y_TOP, RAMP, SLOPE = -0.015, 0.010, 0.66   # squash starts under the frame; slope 1 -> SLOPE over RAMP metres
Z_FRONT, Z_FULL = 0.002, 0.010             # blend 0 in front of the front strap (guard, trigger) -> 1 on the grip

# flutes
AXIS = np.array([0.00133816, 0.0206258])   # cylinder axis (x, y), along z
Z0, Z1 = -0.0675, -0.052                   # smooth outer section between the front chamfer and the band
FLUTE_DEG = 59.4                           # flats between the chambers sit at 59.4 + 60k degrees
FLUTE_R, FLUTE_C = 0.0048, 0.0206          # groove radius, groove axis distance from the cylinder axis (bottom at 15.8 mm)
FLUTE_ZA, FLUTE_ZB = Z0 + FLUTE_R, Z1 - FLUTE_R   # straight run; ball ends reach Z0 / Z1 exactly
SUB = 12                                   # barycentric subdivision of each spanning facet


def prim(j, b, node):
    nd = next(n for n in j['nodes'] if n.get('name') == node)
    pr = j['meshes'][nd['mesh']]['primitives'][0]
    at = pr['attributes']

    def get(i):
        return g.accessor(j, b, i).astype(np.float64)
    return pr, get(at['POSITION']), get(at['NORMAL']), get(at['TEXCOORD_0']), g.accessor(j, b, pr['indices']).reshape(-1, 3).astype(np.int64)


def put(j, b, pr, P, N, UV, I):
    big = len(P) > 65535
    arrs = (('POSITION', P.astype(np.float32), 5126, 34962), ('NORMAL', N.astype(np.float32), 5126, 34962),
            ('TEXCOORD_0', UV.astype(np.float32), 5126, 34962),
            ('indices', I.reshape(-1).astype(np.uint32 if big else np.uint16), 5125 if big else 5123, 34963))
    for key, arr, ct, tgt in arrs:
        while len(b) % 4:
            b.append(0)
        data = arr.tobytes()
        j['bufferViews'].append({'buffer': 0, 'byteOffset': len(b), 'byteLength': len(data), 'target': tgt})
        b += data
        a = j['accessors'][pr['indices'] if key == 'indices' else pr['attributes'][key]]
        a.update(bufferView=len(j['bufferViews']) - 1, byteOffset=0, componentType=ct, count=len(arr))
        if key == 'POSITION':
            a['min'], a['max'] = arr.min(0).tolist(), arr.max(0).tolist()


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def squash(y):
    """f(y), f'(y): identity above Y_TOP, slope easing 1 -> SLOPE over RAMP, then SLOPE."""
    d = np.maximum(Y_TOP - y, 0.0)
    k = (1 - SLOPE) / RAMP
    f = np.where(d < RAMP, Y_TOP - (d - k * d * d / 2), Y_TOP - (RAMP - (1 - SLOPE) * RAMP / 2) - SLOPE * (d - RAMP))
    df = np.where(d < RAMP, 1 - k * d, SLOPE)
    return np.where(y >= Y_TOP, y, f), np.where(y >= Y_TOP, 1.0, df)


def grip(j, b):
    pr, P, N, UV, I = prim(j, b, 'body')
    t = np.clip((P[:, 2] - Z_FRONT) / (Z_FULL - Z_FRONT), 0, 1)
    w, dw = t * t * (3 - 2 * t), np.where((t > 0) & (t < 1), 6 * t * (1 - t) / (Z_FULL - Z_FRONT), 0.0)
    f, df = squash(P[:, 1])
    a = 1 + w * (df - 1)           # dY/dy
    c = dw * (f - P[:, 1])         # dY/dz
    P = P.copy()
    P[:, 1] += w * (f - P[:, 1])
    N = unit(np.stack([N[:, 0], N[:, 1] / a, N[:, 2] - c * N[:, 1] / a], 1))
    put(j, b, pr, P, N, UV, I)
    return P[:, 1].min()


def groove_r(th, z):
    """Radius of the groove surface at polar angle th (rad) and z; +inf where no groove reaches."""
    dz = np.where(z < FLUTE_ZA, FLUTE_ZA - z, np.where(z > FLUTE_ZB, z - FLUTE_ZB, 0.0))
    rf2 = FLUTE_R * FLUTE_R - dz * dz
    out = np.full(np.shape(z), np.inf)
    for k in range(6):
        dt = (th - np.radians(FLUTE_DEG + 60 * k) + np.pi) % (2 * np.pi) - np.pi
        lat = FLUTE_C * np.sin(dt)
        h = rf2 - lat * lat
        ok = (h > 0) & (np.cos(dt) > 0)
        r = FLUTE_C * np.cos(dt) - np.sqrt(np.where(ok, h, 0))
        out = np.where(ok, np.minimum(out, r), out)
    return out


def dent(p):
    q = p[..., :2] - AXIS
    r = np.linalg.norm(q, axis=-1)
    gr = groove_r(np.arctan2(q[..., 1], q[..., 0]), p[..., 2])
    s = np.where(gr < r, gr / np.maximum(r, 1e-12), 1.0)
    out = p.copy()
    out[..., :2] = AXIS + q * s[..., None]
    return out


def rotate(v, a, b_):
    """Rotates rows of v by the rotation taking unit a to unit b_ (row-wise)."""
    axis = np.cross(a, b_)
    s = np.linalg.norm(axis, axis=1, keepdims=True)
    cth = np.sum(a * b_, 1, keepdims=True)
    k = axis / np.maximum(s, 1e-12)
    return v * cth + np.cross(k, v) * s + k * np.sum(k * v, 1, keepdims=True) * (1 - cth)


def grid():
    ij = [(i, k) for i in range(SUB + 1) for k in range(SUB + 1 - i)]
    W = np.array([((SUB - i - k) / SUB, i / SUB, k / SUB) for i, k in ij])
    idx = {v: n for n, v in enumerate(ij)}
    sub = []
    for i in range(SUB):
        for k in range(SUB - i):
            sub.append((idx[(i, k)], idx[(i + 1, k)], idx[(i, k + 1)]))
            if i + k < SUB - 1:
                sub.append((idx[(i + 1, k)], idx[(i + 1, k + 1)], idx[(i, k + 1)]))
    return W, np.array(sub)


def flutes(j, b):
    pr, P, N, UV, I = prim(j, b, 'cylinder')
    z = P[:, 2]
    r = np.linalg.norm(P[:, :2] - AXIS, axis=1)
    r0, r1 = (np.abs(z - Z0) < 2e-4) & (r > 0.0165), (np.abs(z - Z1) < 2e-4) & (r > 0.0165)
    span = (r0 | r1)[I].all(1) & r0[I].any(1) & r1[I].any(1)
    assert span.sum() == 144, span.sum()
    W, sub = grid()
    corner = W.max(1) == 1
    nP, nN, nUV, nI = [P], [N], [UV], [I[~span]]
    base = len(P)
    eps = 2e-5
    for t in I[span]:
        A = P[t]
        fn = unit(np.cross(A[1] - A[0], A[2] - A[0]))
        if np.dot(fn, N[t].sum(0)) < 0:
            fn = -fn
        pts = W[:, :1] * A[0] + W[:, 1:2] * A[1] + W[:, 2:3] * A[2]
        t1 = unit(A[1] - A[0])
        t2 = np.cross(fn, t1)
        dp = dent(pts)
        if np.abs(dp - pts).max() < 1e-7:   # no groove reaches this facet: keep it as it was
            nI.append(t[None])
            continue
        n_d = unit(np.cross(dent(pts + eps * t1) - dent(pts - eps * t1), dent(pts + eps * t2) - dent(pts - eps * t2)))
        n_d = np.where((n_d @ fn)[:, None] < 0, -n_d, n_d)
        nrm = unit(rotate(unit(W @ N[t]), np.broadcast_to(fn, (len(W), 3)), n_d))
        dp[corner] = pts[corner]     # corners stay bit-exact (shared with the neighbouring facets)
        nP.append(dp)
        nN.append(nrm)
        nUV.append(W @ UV[t])
        nI.append(sub + base)        # same winding as the source facet
        base += len(W)
    P2, N2, UV2, I2 = np.concatenate(nP), np.concatenate(nN), np.concatenate(nUV), np.concatenate(nI)
    put(j, b, pr, P2, N2, UV2, I2)
    mid = np.abs(P2[:, 2] - (Z0 + Z1) / 2) < 0.004
    return np.linalg.norm(P2[:, :2] - AXIS, axis=1)[mid].min(), len(P2)


def main():
    j, b = g.read_glb(PATH)
    ex = j['asset'].setdefault('extras', {})
    if 'aw_r14_grip' not in ex:
        print('revolver grip squashed, butt y %.4f' % grip(j, b))
        ex['aw_r14_grip'] = True
    if 'aw_r14_flutes' not in ex:
        print('revolver flutes cut, groove bottom r %.4f, cylinder verts %d' % flutes(j, b))
        ex['aw_r14_flutes'] = True
    b = g.compact(j, b)
    g.write_glb(PATH, j, b)


if __name__ == '__main__':
    main()
