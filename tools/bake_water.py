#!/usr/bin/env python3
"""Bake the water wave + caustic samplers into the caustics texture (pack/textures/rand.png).

Port of 'Caustic Photon - Gerstner-Voronoise (baked)'. rand.png is 8 layers of 512 px stacked vertically:
    layer 0  sampler 1 : Gerstner. R,G = slope (d/du, d/dv, *0.5+0.5, +-1), B = height
    layer 2  sampler 3 : caustic tile (Voronoi edge N=6)  grey
    layer 3            : Voronoise gradient. R,G = gradient in uv units (/ VN_GRAD_MAX * 0.5 + 0.5), B = Voronoise height
    layer 5  sampler 6 : caustic tile (Voronoi edge N=3)  grey
    layer 7  sampler 8 : caustic tile (Voronoi edge N=9)  grey
Layers 1, 4, 6 (cloud Worley + baked clouds) are NOT touched (see tools/bake_clouds.py).
Prints CAUSTIC_TILE_MEAN: copy it into lib/water_caustics.glsl if you change a parameter below.
Usage: python tools/bake_water.py        (needs numpy + Pillow)
"""
import numpy as np
from pathlib import Path
from PIL import Image

N = 512
TAU = 2 * np.pi
TEX = Path(__file__).resolve().parent.parent / "pack/textures/rand.png"
VN_GRAD_MAX = 6.0
# parameters of the HTML defaults
SHARP, DC, MG, VN, WARP = 4.0, 0.0, 0.0, 0.4, 0.0
TILES = [  # (layer, mask rgb)
    (2, (0, 1, 0)),
    (5, (1, 0, 0)),
    (7, (0, 0, 1)),
]

ii = (np.arange(N) + 0.5) / N
U, V = np.meshgrid(ii, ii)          # U = column (x), V = row (y)


def hash2(px, py):
    a = px * 127.1 + py * 311.7
    b = px * 269.5 + py * 183.3
    return (np.sin(a) * 43758.5453) % 1.0, (np.sin(b) * 43758.5453) % 1.0


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def gerstner():
    K = [(2, 1), (1, -3), (4, 2), (-3, 5), (6, -1)]
    W = [1.0, 0.9, 0.8, 0.7, 0.6]
    h = np.zeros_like(U); gx = np.zeros_like(U); gy = np.zeros_like(U)
    for i, (kx, ky) in enumerate(K):
        kl = np.hypot(kx, ky); a = 0.03 * W[i] / kl
        ph = TAU * (kx * U + ky * V) + i * 1.7
        s, c = np.sin(ph), np.cos(ph)
        h += a * s; gx += a * TAU * kx * c; gy += a * TAU * ky * c
    return gx, gy, h


def edge(n, sd):
    x, y = U * n, V * n
    ipx, ipy = np.floor(x), np.floor(y); fx, fy = x - ipx, y - ipy
    d1 = np.full_like(U, 8.0); d2 = np.full_like(U, 8.0)
    for j in (-1, 0, 1):
        for i in (-1, 0, 1):
            hx, hy = hash2((ipx + i) % n + sd, (ipy + j) % n + sd)
            rx, ry = i + hx - fx, j + hy - fy
            d = rx * rx + ry * ry
            m = d < d1
            d2 = np.where(m, d1, np.where(d < d2, d, d2)); d1 = np.where(m, d, d1)
    return np.clip(np.sqrt(d2) - np.sqrt(d1), 0, 1)


def vnoise(n, vv=1.0):
    x, y = U * n, V * n
    ipx, ipy = np.floor(x), np.floor(y); fx, fy = x - ipx, y - ipy
    k = 1 + 63 * (1 - vv) ** 6
    a = np.zeros_like(U); wt = np.zeros_like(U)
    for j in range(-2, 3):
        for i in range(-2, 3):
            hx, hy = hash2((ipx + i) % n + 5.0, (ipy + j) % n + 5.0)
            z, _ = hash2(hx * 7, hy * 7)
            w = (1 - smoothstep(0, 1.414, np.hypot(i + hx - fx, j + hy - fy))) ** k
            a += z * w; wt += w
    return a / np.maximum(wt, 1e-4)


def bil(img, u, v):
    """GL style bilinear fetch with REPEAT, u / v in uv units."""
    x, y = u * N - 0.5, v * N - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    if img.ndim == 3:
        fx, fy = fx[..., None], fy[..., None]
    x0m, x1m, y0m, y1m = x0 % N, (x0 + 1) % N, y0 % N, (y0 + 1) % N
    return ((img[y0m, x0m] * (1 - fx) + img[y0m, x1m] * fx) * (1 - fy)
            + (img[y1m, x0m] * (1 - fx) + img[y1m, x1m] * fx) * fy)


def main():
    gx, gy, h = gerstner()
    vo = vnoise(6.0)
    edges = np.stack([edge(3, 7.0), edge(6, 1.0), edge(9, 13.0)], -1)   # rgb = N 3, 6, 9
    tex = np.array(Image.open(TEX).convert("RGBA"))
    assert tex.shape[:2] == (8 * N, N), tex.shape

    def put(layer, rgb):
        tex[layer * N:(layer + 1) * N, :, :3] = np.clip(np.round(rgb * 255), 0, 255).astype(np.uint8)
        tex[layer * N:(layer + 1) * N, :, 3] = 255

    # layer 0: Gerstner
    put(0, np.stack([np.clip(gx, -1, 1) * 0.5 + 0.5, np.clip(gy, -1, 1) * 0.5 + 0.5, np.clip(h * 8 + 0.5, 0, 1)], -1))
    # layer 3: Voronoise gradient (central difference of the baked field, uv units)
    dvx = (np.roll(vo, -1, 1) - np.roll(vo, 1, 1)) * (N / 2.0)
    dvy = (np.roll(vo, -1, 0) - np.roll(vo, 1, 0)) * (N / 2.0)
    print("voronoise gradient max abs %.2f  (VN_GRAD_MAX %.1f)" % (max(abs(dvx).max(), abs(dvy).max()), VN_GRAD_MAX))
    put(3, np.stack([np.clip(dvx / VN_GRAD_MAX, -1, 1) * 0.5 + 0.5, np.clip(dvy / VN_GRAD_MAX, -1, 1) * 0.5 + 0.5, vo], -1))

    # caustic tiles (the per frame shader of the HTML evaluated at T = 0)
    s = 0.0
    tiles = {}
    for layer, mask in TILES:
        m = np.array(mask, dtype=float)
        pu = U + (bil(vo, U + 0.0, V) - 0.5) * VN * 0.35
        pv = V + (bil(vo, U + 0.31, V + 0.31) - 0.5) * VN * 0.35
        e1 = (bil(edges, pu, pv) * m).sum(-1)
        e2 = (bil(edges, pu + 0.5, pv + 0.5) * m).sum(-1)
        r1, r2, gl = np.exp(-e1 * SHARP), np.exp(-e2 * SHARP), np.exp(-e1 * SHARP * 0.3)
        c = 0.1 + ((r1 + r2) * 0.45 + gl * 0.3) * 0.62 * (1 - 0.4 * MG) + r1 * r2 * 0.4
        c = np.clip(c, 0, 1)
        tiles[layer] = c
        put(layer, np.stack([c, c, c], -1))
    # mean of the caustic value of the HTML (caus(): three tiles, uv, uv*.62+.31, uv*1.7-.17)
    a, b, c = tiles[2], tiles[5], tiles[7]
    bu, bv = (U * 0.62 + 0.31), (V * 0.62 + 0.31)
    cu, cv = (U * 1.7 - 0.17), (V * 1.7 - 0.17)
    A, B, C = a, bil(b, bu, bv), bil(c, cu, cv)
    val = A * B * 1.8 + (A + B + C) * 0.2
    print("CAUSTIC_TILE_MEAN %.4f   (mean of pow(val, 1.5))" % np.mean(np.power(val, 1.5)))
    Image.fromarray(tex, "RGBA").save(TEX, optimize=True)
    print("wrote", TEX)


if __name__ == "__main__":
    main()
