"""Finds normal maps the engine reads upside down: python3 -I tools/normal_green.py [files]   (exit 1 when one is)
A normal map is the slope of one height field, so only one reading of its green channel fits a real surface: green up, the
OpenGL form glTF and Godot read, or green down, the DirectX form, whose seams and screws light from the wrong side. Both are
integrated and the one with the smaller misfit wins; near equal, the map cannot tell. A DirectX map is right when its .import
sets process/normal_map_invert_y=true, so the file itself never has to be encoded again."""
import glob
import os
import sys

import numpy as np
from PIL import Image

SURE = 0.85  # the better reading's misfit is at most this share of the other's


def misfit(across, down):
    """The share of a slope field that no height field explains, 0 to 1."""
    h, w = across.shape
    u = np.fft.fftfreq(w) * 2j * np.pi
    v = (np.fft.fftfreq(h) * 2j * np.pi)[:, None]
    a, d = np.fft.fft2(across), np.fft.fft2(down)
    size = np.abs(u) ** 2 + np.abs(v) ** 2
    size[0, 0] = 1.0
    height = (np.conj(u) * a + np.conj(v) * d) / size
    left = (np.abs(u * height - a) ** 2 + np.abs(v * height - d) ** 2).sum()
    return float(left / max((np.abs(a) ** 2 + np.abs(d) ** 2).sum(), 1e-9))


def form(image):
    n = np.asarray(image.convert('RGB')).astype(np.float64) / 127.5 - 1.0
    n -= n.mean((0, 1))
    gl, dx = misfit(-n[..., 0], n[..., 1]), misfit(-n[..., 0], -n[..., 1])
    return ('directx' if dx < gl * SURE else 'opengl' if gl < dx * SURE else 'unclear'), gl, dx


def inverted(path):
    path += '.import'
    return os.path.exists(path) and 'process/normal_map_invert_y=true' in open(path).read()


if __name__ == '__main__':
    models = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../addons/fc_weapons/assets/models')
    wrong = 0
    # A normal map is known by its import setting: some are named _nor_gl or Image_2.
    listed = [p[:-7] for p in sorted(glob.glob(models + '/*.import')) if 'compress/normal_map=1' in open(p).read()]
    for path in sys.argv[1:] or listed:
        kind, gl, dx = form(Image.open(path))
        flip = inverted(path)
        bad = kind == ('opengl' if flip else 'directx')
        wrong += bad
        print('%-62s %-8s gl %.3f dx %.3f%s%s' % (os.path.basename(path), kind, gl, dx, ' inverted' if flip else '', '  WRONG' if bad else ''))
    sys.exit(1 if wrong else 0)
