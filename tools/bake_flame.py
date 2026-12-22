#!/usr/bin/env python3
# Writes fire_tongues.png (4x2 flame tongues) and cloud_puff.png into a folder: python3 tools/bake_flame.py addons/fc_weapons/fx
# Needs numpy and Pillow. Fractal value noise bends a teardrop and tears its edge; the heat inside picks the colour.
import sys
from pathlib import Path

import numpy as np
from PIL import Image

N = 128
COLS, ROWS = 4, 2
HEAT = np.array([0.0, 0.25, 0.5, 0.75, 1.0])
RED = np.array([0.72, 0.88, 1.0, 1.0, 1.0])
GREEN = np.array([0.12, 0.22, 0.42, 0.68, 0.90])
BLUE = np.array([0.02, 0.03, 0.06, 0.16, 0.48])


def octave(rng, cells_x, cells_y):
    grid = rng.random((cells_y + 1, cells_x + 1))

    def axis(cells):
        at = np.linspace(0, cells, N, endpoint=False)
        i = at.astype(int)
        f = at - i
        return i, f * f * (3 - 2 * f)

    ix, fx = axis(cells_x)
    iy, fy = axis(cells_y)
    top = grid[iy][:, ix] * (1 - fx) + grid[iy][:, ix + 1] * fx
    low = grid[iy + 1][:, ix] * (1 - fx) + grid[iy + 1][:, ix + 1] * fx
    return top * (1 - fy[:, None]) + low * fy[:, None]


def noise(rng, x, y, weights=(0.5, 0.27, 0.15, 0.08)):
    total = sum(octave(rng, x << k, y << k) * w for k, w in enumerate(weights))
    return (total - total.min()) / (total.max() - total.min())


def tongue(rng):
    v, u = np.mgrid[0:N, 0:N] / (N - 1.0)
    up = 1.0 - v
    bend = (noise(rng, 2, 3) - 0.5) * 0.55 * up ** 0.8
    x = np.abs(u - 0.5 + bend) * 2.0
    width = 0.74 * np.clip(up / 0.16, 0, 1) ** 0.5 * np.clip((0.93 - up) / 0.77, 0, 1) ** 0.75
    torn = (noise(rng, 5, 3) - 0.5) * (0.35 + 0.75 * up)
    body = 1.0 - x / np.maximum(width, 1e-3) + torn
    border = np.clip(np.minimum(np.minimum(u, 1 - u), np.minimum(v, up)) / 0.07, 0, 1)
    alpha = np.clip(body / 0.35, 0, 1) * border * np.clip(up / 0.2, 0, 1)
    heat = np.clip(body * 1.05 - up * 0.45 + 0.15, 0, 1)
    colour = [np.interp(heat, HEAT, c) for c in (RED, GREEN, BLUE)]
    return np.dstack(colour + [alpha])


def puff(rng):
    y, x = np.mgrid[0:N, 0:N]
    r = np.hypot(x - (N - 1) / 2, y - (N - 1) / 2) / (N / 2)
    n = noise(rng, 4, 4)
    alpha = np.clip((1.0 - r - (n - 0.5) * 0.6) / 0.3, 0, 1) * np.clip((1.0 - r) / 0.1, 0, 1)
    light = 0.70 + 0.30 * n
    return np.dstack([light, light, light, alpha])


def save(rgba, path):
    Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA").save(path)


def main():
    out = Path(sys.argv[1])
    rng = np.random.default_rng(7)
    rows = [np.hstack([tongue(rng) for _ in range(COLS)]) for _ in range(ROWS)]
    save(np.vstack(rows), out / "fire_tongues.png")
    save(puff(rng), out / "cloud_puff.png")


main()
