"""Models the small parts of this pack (the 11 attachments) as source GLBs for the shared texture bake.
Run: blender -b -P tools/build_small_parts.py -- <out dir> [<name>...]   (no names: all)
The attachments keep the layout of tools/make_attachments.gd PARTS (read from that file, so the sockets, optic lines and `*_glass` meshes stay
where the game expects them); each part is rebuilt as a bevelled box or a chamfered lathe at KIT_SEG=128 KIT_BOX_SEG=10 (env, see blender_mesh_kit.py) for the high-poly attachments, then dressed: picatinny cross bars on
rails, hex screws on mounts, knurled bands and dials, turret caps, seam rings on long tubes.
Output: <out>/<name>.glb for every part (attachments by id). Textures come from addons/gs_weapon/tools/texbake/tex_pipeline.sh.
After the bake run tools/shape_angled_grip.py on the shipped angled_grip.glb (its wedge is not a box)."""
import bpy, bmesh, sys, os, re, math
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from blender_mesh_kit import *  # noqa: E402,F403  (Mesh, lathe, box, screw, build, ...)



# ------------------------------------------------------------------------------ attachments from make_attachments.gd
def read_parts():
    src = open(os.path.join(HERE, 'make_attachments.gd')).read()
    body = src[src.index('const PARTS := {'):]
    body = body[:body.index('\n}\n')]
    out, cur = {}, None
    for line in body.splitlines():
        m = re.match(r'\t"(\w+)": \[', line)
        if m:
            cur = out.setdefault(m.group(1), [])
            continue
        if cur is not None and line.strip().startswith('["'):
            txt = line.strip().rstrip(',').replace('Vector3', '')
            cur.append(eval(txt))
    return out


def attachment(parts):
    ms = []
    for p in parts:
        name, kind, size, pos, mat = p[:5]
        turn = p[5] if len(p) > 5 else None
        mat = ALIAS.get(mat, mat)
        rotation = None
        if turn is not None and any(turn):
            nz = [(a, d) for a, d in zip('xyz', turn) if d]
            assert len(nz) == 1, name
            rotation = nz
        dark_band = mat == 'dark' and kind in ('ring', 'tube') and size[1] <= 0.014 and size[0] >= 0.0105
        knurl = dict(teeth=36, depth=0.045) if dark_band and not name.startswith('eye') else {}
        glass = mat.endswith('_glass')
        segs = 32 if glass else SEG
        if kind == 'box':
            # a pane stays unbevelled: bevel normals bend a glossy flat face into two round glints
            m = box(size[0], size[1], size[2], mat, bevel=0.0 if glass else None)
        elif kind == 'tube':
            if glass or name in ('bore', 'emitter', 'reticle', 'face'):
                m = chamfered_tube(size[0], size[2], size[1], mat, c=0.0, segs=segs)
            else:
                m = chamfered_tube(size[0], size[2], size[1], mat, segs=segs, **knurl)
        else:
            m = chamfered_ring(size[0], size[1], size[2], mat, segs=SEG, **knurl)
        m.name = name
        m.xf(rotation, pos)
        ms.append((name, m))
        # ---- dressing
        if kind == 'box' and name == 'rail' and not rotation:
            sx, sy, sz = size
            n = int((sz - 0.008) / 0.0072)
            for i in range(n):
                z = pos[2] - (n - 1) * 0.0072 / 2 + i * 0.0072
                for sgn in (-1, 1):
                    b = box(0.0042, 0.0013, 0.0034, 'dark', bevel=0.0004, seg=1).xf(None, (pos[0] + sgn * (sx / 2 - 0.0019), pos[1] + sy / 2 + 0.0004, z))
                    ms.append(('%s_bar_%d_%d' % (name, i, sgn), b))
        elif kind == 'box' and not rotation and mat in ('metal', 'polymer') and size[0] >= 0.006 and max(size[1], size[2]) >= 0.020 and not name.startswith(('rib', 'port', 'extension')):
            sx, sy, sz = size
            along = 2 if sz >= sy else 1
            L = size[along]
            other = size[3 - along]
            rs = max(0.0011, min(0.0022, 0.3 * other))
            for sgn in (-1, 1):
                for sgn2 in (-1, 1):
                    off = [0.0, 0.0, 0.0]
                    off[along] = sgn2 * 0.3 * L
                    at = (pos[0] + sx / 2, pos[1] + off[1], pos[2] + off[2])
                    ms.append(('%s_screw' % name, screw(at, (1, 0, 0), rs)))
                    break
                break
            if sx >= 0.014:  # a clamped mount: the far side too
                for sgn2 in (-1, 1):
                    off = [0.0, 0.0, 0.0]
                    off[along] = sgn2 * 0.3 * L
                    ms.append(('%s_screw' % name, screw((pos[0] - sx / 2, pos[1] + off[1], pos[2] + off[2]), (-1, 0, 0), rs)))
        if kind == 'tube' and mat == 'practice' and name == 'band':
            # rivets round the painted band, seated on its rim (the band is a short fat drum)
            r0 = size[0]
            for i in range(28):
                a = 2 * math.pi * i / 28
                for dz in (-0.45, 0.45):
                    sc = screw((r0, 0, 0), (1, 0, 0), 0.0016)
                    sc.xf([('z', math.degrees(a))], (pos[0], pos[1], pos[2] + dz * 0.016))
                    ms.append(('band_rivet', sc))
        if kind == 'tube' and name.startswith('turret') and not glass:
            r0 = size[0]
            cap = chamfered_ring(r0 * 1.32, 0.0026, r0 * 0.5, 'dark', segs=SEG, teeth=24, depth=0.06)
            if rotation:
                # tube lies along the turned axis; the turret's outer end is its +Z end turned
                top = rot((0, 0, size[1] / 2 + 0.0004), rotation[0][0], rotation[0][1])
            else:
                top = (0, 0, size[1] / 2 + 0.0004)
            cap.xf(rotation, (pos[0] + top[0], pos[1] + top[1], pos[2] + top[2]))
            ms.append((name + '_cap', cap))
        if kind in ('tube', 'ring') and mat == 'metal' and size[1] >= 0.05 and size[0] >= 0.012 and not rotation and not glass:
            for f in (0.28, 0.72):
                z = pos[2] + size[1] / 2 - size[1] * f
                seam = chamfered_ring(size[0] * 1.025, 0.0016, size[0] * 0.9, 'dark', c=0.0005)
                seam.xf(None, (pos[0], pos[1], z))
                ms.append((name + '_seam', seam))
    return ms


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    out_dir, only = args[0], args[1:]
    os.makedirs(out_dir, exist_ok=True)
    atts = read_parts()
    models = {}
    for k, v in atts.items():
        models[k] = lambda v=v: attachment(v)
    for name, fn in models.items():
        if only and name not in only:
            continue
        build(name, fn(), out_dir)


main()
