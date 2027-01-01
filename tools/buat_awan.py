#!/usr/bin/env python3
"""Panggang peta awan (port cloudMaps() dari awan_groundfog_voxel.html) ke layer 5..9 pack/textures/rand.png.
Layer 5-8: 64 irisan tinggi 128x128 (RGB = tahap 1..3). Layer 9: Worley 32^3 (R, G). Layer 10-11: tahap 4."""
import math
from pathlib import Path
import numpy as np
from PIL import Image

X, Y = 128, 64
V = (3600 / X, 640 / Y, 3600 / X)
maps = np.zeros((Y, X, X, 4), np.uint8)   # [tinggi, z, x] = 4 tahap tumbuh
for tahap, G in enumerate([1.0, 1.35, 1.75, 2.3]):
    seed = 21
    def rnd():
        global seed
        seed = (seed * 16807) % 2147483647
        return seed / 2147483647
    S = np.full((Y, X, X), -200.0, np.float32)
    GV = 1 + (G - 1) * .45
    def blob(C, o, R0, base):
        c = (C[0] + o[0] * G, 40 + o[1] * GV, C[1] + o[2] * G)
        R = R0 * G; q = G / GV
        ext = (R + 90, (R + 90) / q, R + 90)
        lo = [math.floor((c[a] - ext[a]) / V[a]) for a in range(3)]
        hi = [math.ceil((c[a] + ext[a]) / V[a]) for a in range(3)]
        ys = np.arange(max(0, lo[1]), min(Y - 1, hi[1]) + 1)
        zs = np.arange(lo[2], hi[2] + 1); xs = np.arange(lo[0], hi[0] + 1)
        if not len(ys): return
        py = ((ys + .5) * V[1])[:, None, None]
        pz = ((zs + .5) * V[2])[None, :, None]; px = ((xs + .5) * V[0])[None, None, :]
        d = np.sqrt((px - c[0]) ** 2 + ((py - c[1]) * q) ** 2 + (pz - c[2]) ** 2)
        v = np.minimum(R - d, py - base)
        idx = np.ix_(ys, zs % X, xs % X)
        p = S[idx].astype(np.float64)
        k = np.maximum(30 - np.abs(v - p), 0) / 30
        S[idx] = np.maximum(v, p) + k * k * 7
    for gz in range(5):
        for gx in range(5):
            size = 110 + rnd() * 230
            C = ((gx + rnd()) * 720, (gz + rnd()) * 720); h = size * .22
            blob(C, (0, h, 0), size * .5, 4)
            for _ in range(34):
                a = rnd() * 6.283; m = math.sqrt(rnd()); up = (1 - m) * size * .62 * rnd()
                blob(C, (math.cos(a) * m * size, h + up, math.sin(a) * m * size * .75), size * (.16 + .22 * rnd() * (1 - m * .5)), 4)
    maps[..., tahap] = np.clip((S.astype(np.float64) + 200) * .85, 0, 255).astype(np.uint8)

N = 32
def layer(f, sd):
    I, J, K = np.meshgrid(np.arange(f), np.arange(f), np.arange(f), indexing='ij')
    def hh(c):
        v = np.sin(I * 127.1 + J * 311.7 + K * 74.7 + c * 53.3 + sd) * 43758.5453
        return v - np.floor(v)
    H = [hh(0), hh(1), hh(2)]
    u = (np.arange(N) + .5) / N * f
    z, y, x = np.meshgrid(u, u, u, indexing='ij')
    m = np.ones_like(x)
    for c in (-1, 0, 1):
        for b in (-1, 0, 1):
            for a in (-1, 0, 1):
                i = np.floor(x).astype(int) + a; j = np.floor(y).astype(int) + b; k = np.floor(z).astype(int) + c
                w = (i % f, j % f, k % f)
                m = np.minimum(m, np.sqrt((i + H[0][w] - x) ** 2 + (j + H[1][w] - y) ** 2 + (k + H[2][w] - z) ** 2))
    return 1 - m
a, b, c = layer(4, 1), layer(8, 2), layer(12, 3)
W = np.zeros((N, N, N, 4), np.uint8); W[..., 3] = 255   # [z, y, x]
W[..., 0] = ((a * .625 + b * .25 + c * .125) * 255).astype(np.uint8)
W[..., 1] = ((b * .65 + c * .35) * 255).astype(np.uint8)

tiles = np.zeros((7, 512, 512, 4), np.uint8); tiles[..., 3] = 255
for k in range(Y):
    t, s = divmod(k, 16); cy, cx = divmod(s, 4)
    tiles[t, cy * 128:(cy + 1) * 128, cx * 128:(cx + 1) * 128, :3] = maps[k, ..., :3]
    # tahap ke-4 disimpan terpisah (3 irisan per texel RGB, layer 10..11): kanal alfa tidak dipakai
    u, ch = divmod(k, 3); t4, s4 = divmod(u, 16); y4, x4 = divmod(s4, 4)
    tiles[5 + t4, y4 * 128:(y4 + 1) * 128, x4 * 128:(x4 + 1) * 128, ch] = maps[k, ..., 3]
for k in range(N):
    cy, cx = divmod(k, 16)
    tiles[4, cy * 32:(cy + 1) * 32, cx * 32:(cx + 1) * 32] = W[k]

tex = Path(__file__).resolve().parent.parent / "pack/textures/rand.png"
atlas = np.array(Image.open(tex).convert("RGBA"))[:5 * 512]   # layer 0..4 dipertahankan
Image.fromarray(np.concatenate([atlas, tiles.reshape(-1, 512, 4)])).save(tex, optimize=True)
print("layer 5..11 ditulis; cakupan tahap", [round(float((maps[..., i] > 170).mean()), 3) for i in range(4)])
