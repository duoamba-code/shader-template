#!/usr/bin/env python3
"""Panggang pola caustic berulang (512x512) lalu tambahkan sebagai layer pack/textures/rand.png."""
from pathlib import Path
import numpy as np
from PIL import Image
N, S = 6, 512
rng = np.random.default_rng(7)
y, x = np.mgrid[0:S, 0:S] / S
t = 2 * np.pi
u = (x + 0.035 * np.sin(t * (2 * y + x)) + 0.015 * np.sin(t * (5 * y))) * N
v = (y + 0.035 * np.sin(t * (2 * x - y)) + 0.015 * np.sin(t * (4 * x))) * N
pts = rng.uniform(0.1, 0.9, (N, N, 2))
d = []
for j in range(-2, 3):
    for i in range(-2, 3):
        cx, cy = np.floor(u).astype(int) + i, np.floor(v).astype(int) + j
        p = pts[cy % N, cx % N]
        d.append(np.hypot(u - cx - p[..., 0], v - cy - p[..., 1]))
d = np.sort(np.stack(d), axis=0)
edge = d[1] - d[0]
c = 0.75 * np.exp(-(edge / 0.07) ** 2) + 0.25 * np.exp(-edge / 0.25)
a = (np.clip(c, 0, 1) * 255).astype(np.uint8)
tex = Path(__file__).resolve().parent.parent / "pack/textures/rand.png"
atlas = Image.open(tex).convert("RGBA")
layer = atlas.height // S
out = Image.new("RGBA", (S, atlas.height + S))
out.paste(atlas, (0, 0))
out.paste(Image.fromarray(np.dstack([a, a, a, np.full_like(a, 255)]), "RGBA"), (0, atlas.height))
out.save(tex)
b = np.roll(a[::-1].T, (137, 291), (0, 1))
print("layer", layer, "rata-rata min", np.minimum(a, b).mean() / 255, "rata-rata", a.mean() / 255)
Image.fromarray(a).save("/tmp/tile.png")
