#!/usr/bin/env python3
"""Flipbook riak hujan -> pack/textures/rain_ripple.png.
Atlas 4x8, 32 frame 256x256, loop + tileable. R,G = kemiringan x,z (128 = nol)."""
from pathlib import Path
import numpy as np
from PIL import Image

SIZE, FRAMES, DROPS, PUNCAK = 256, 32, 22, 0.58
TEX = Path(__file__).resolve().parent.parent / "pack/textures/rain_ripple.png"
rng = np.random.default_rng(11)
pos = []
while len(pos) < DROPS:
    p = rng.random(2)
    if all(np.hypot(*((p - q + .5) % 1 - .5)) > .12 for q in pos):
        pos.append(p)
start = (rng.permutation(DROPS) + rng.random(DROPS)) / DROPS
size = rng.uniform(.7, 1.15, DROPS)
amp = rng.uniform(.6, 1.0, DROPS)
z, x = (np.mgrid[0:SIZE, 0:SIZE] + .5) / SIZE      # baris = +Z dunia

slopes = []
for f in range(FRAMES):
    h = np.zeros((SIZE, SIZE))
    for (px, pz), t0, k, a in zip(pos, start, size, amp):
        t = ((f / FRAMES - t0) % 1) / .9
        if t >= 1: continue
        r = np.hypot((x - px + .5) % 1 - .5, (z - pz + .5) % 1 - .5) * 4.5 / k
        d = r - (.02 + .40 * t ** .6)
        lebar = np.where(d > 0, .022, .036 + .07 * t)
        gel = np.cos(2 * np.pi * d / (.066 + .025 * t)) * np.exp(-(d / lebar) ** 2)
        jet = 1.3 * np.exp(-(r / .035) ** 2) * np.sin(t * 20) * np.exp(-t * 8)
        h += a * (gel * (1 - t) ** 1.3 / np.sqrt(1 + r * 9) * min(1, t * 9) + jet)
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1)
    gz = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    slopes.append(np.dstack([-gx, -gz]))

s = np.array(slopes)
s = np.clip(s * (.45 / np.percentile(np.abs(s), 99.7)), -PUNCAK, PUNCAK)
img = np.full((FRAMES, SIZE, SIZE, 3), 128, np.uint8)
img[..., :2] = np.round(s * 127 + 128)
atlas = np.vstack([np.hstack(img[i:i + 4]) for i in range(0, FRAMES, 4)])
Image.fromarray(atlas, "RGB").save(TEX)
print("rain_ripple.png:", atlas.shape[1], atlas.shape[0])
