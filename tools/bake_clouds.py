#!/usr/bin/env python3
"""Bake the cumulus density + sun light into the caustics texture (pack/textures/rand.png).

Reads the numbers from src/include/lib/clouds.glsl (#define CLOUD_*, CL_*), reads the Worley volume from
layer 1 of rand.png, and writes two layers:
    CLOUD_BK_LAYER_D  density   (R = high byte, G = low byte, 16 bit)
    CLOUD_BK_LAYER_L  sun light (R = high byte, G = low byte, 16 bit)
Each layer is 512x512 and holds CLOUD_BK_NY slices of CLOUD_BK_N x CLOUD_BK_N px, laid out
CLOUD_BK_COLS per row (slice l at ((l % COLS) * N, (l / COLS) * N), top row = small z).

Usage:  python tools/bake_clouds.py [--sun-el 60] [--sun-az 45] [--time 0] [--check]
Needs numpy + Pillow. Run it again after changing any cloud shape define in clouds.glsl.
"""
import argparse, math, re, sys
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
GLSL = ROOT / "src/include/lib/clouds.glsl"
TEX = ROOT / "pack/textures/rand.png"
WORLEY_LAYER = 1


def read_defines(path):
    d = {}
    for m in re.finditer(r"^\s*#define\s+(\w+)\s+([-+]?\d+\.?\d*(?:[eE][-+]?\d+)?)f?\s*(?://.*)?$",
                         path.read_text(encoding="utf-8"), re.M):
        d[m.group(1)] = float(m.group(2))
    return d


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Cloud:
    def __init__(self, D, L, tbake, soft_extra):
        self.D, self.L = D, L
        self.W, self.S = D["CL_W"], D["CL_S"]
        self.t = tbake * D["CLOUD_EVO"] * D["CLOUD_EVO_SCALE"]
        self.soft = D["CLOUD_SOFT"] + soft_extra
        self.thick = D["CLOUD_THICK"]

    # --- same maths as clSlice / clWorley in clouds.glsl (texel (px, py) of layer 1, bilinear by hand) ---
    def _slice(self, k, u, v):
        px = (k % 8.0) * 64.0 + 1.0 + u * 62.0
        py = np.floor(k / 8.0) * 64.0 + 1.0 + v * 62.0
        sx, sy = px - 0.5, py - 0.5
        ix, iy = np.floor(sx).astype(np.int64), np.floor(sy).astype(np.int64)
        fx, fy = (sx - ix)[:, None], (sy - iy)[:, None]
        L = self.L
        a, b, c, d = L[iy, ix], L[iy, ix + 1], L[iy + 1, ix], L[iy + 1, ix + 1]
        return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

    def worley(self, x, y, z, sc):
        nb = max(1.0, math.floor(self.W / sc + 0.5))
        fx, fy, fz = (x * nb / self.W) % 1.0, (y / sc) % 1.0, (z * nb / self.W) % 1.0
        zz = fy * 64.0
        k = np.floor(zz)
        w = (zz - k)[:, None]
        return self._slice(k, fx, fz) * (1 - w) + self._slice((k + 1.0) % 64.0, fx, fz) * w

    def warp(self, x, y, z):
        t = self.t
        w = self.worley(x + t * 0.7, y + t * 0.3, z - t * 0.5, self.S * 1.7) - 0.45
        s = self.D["CLOUD_WARP"]
        return w[:, 0] * s, w[:, 2] * s, w[:, 1] * s          # .xzy

    def body(self, qx, qy, qz, hf, soft):
        """clBody() without the erosion, normalised to 0..1 (the shader multiplies by CLOUD_DENSITY)."""
        t, S, cov = self.t, self.S, self.D["CLOUD_COVERAGE"]
        m = self.worley(qx, np.full_like(qx, t * 0.6), qz, S * 2.0)
        cv = m[:, 0] * 0.75 + m[:, 1] * 0.25
        cover = smoothstep(0.75 - cov, 1.1 - cov, cv)
        top = 0.2 + 0.8 * cover
        prof = smoothstep(0.0, 0.14, hf) * (1.0 - smoothstep(top * 0.4, top, hf))
        n = self.worley(qx, qy - t, qz, S)
        base = n[:, 0] * 0.6 + n[:, 1] * 0.28 + n[:, 2] * 0.12
        d = smoothstep(0.375 - soft * 0.5, 0.375 + soft * 0.5, np.sqrt(cover * prof) * (0.45 + base))
        return np.where((hf > 0.0) & (hf < 1.0), d, 0.0)


def enc16(v):
    q = np.rint(np.clip(v, 0.0, 1.0) * 65535.0).astype(np.int64)
    return q >> 8, q & 255


def dec16(hi, lo):
    return (np.floor(hi / 255.0 * 255 + 0.5) * 256 + np.floor(lo / 255.0 * 255 + 0.5)) / 65535.0


def bk_sample(tex, D, x, y, z, layer):
    """numpy twin of clBk() in clouds.glsl (used by --check)."""
    N, NY, COLS = int(D["CLOUD_BK_N"]), int(D["CLOUD_BK_NY"]), int(D["CLOUD_BK_COLS"])
    img = tex[int(layer) * 512:(int(layer) + 1) * 512].astype(np.float64)
    fx = ((x / D["CL_W"]) % 1.0) * N - 0.5
    fy = ((z / D["CL_W"]) % 1.0) * N - 0.5
    zz = y / D["CLOUD_THICK"] * NY - 0.5
    k = np.floor(zz)

    def lay(l):
        l = np.clip(l, 0, NY - 1).astype(np.int64)
        i0, j0 = np.floor(fx), np.floor(fy)
        wx, wy = fx - i0, fy - j0
        a0, a1 = (i0 % N).astype(np.int64), ((i0 + 1) % N).astype(np.int64)
        b0, b1 = (j0 % N).astype(np.int64), ((j0 + 1) % N).astype(np.int64)
        ox, oy = (l % COLS) * N, (l // COLS) * N

        def f(ax, by):
            p = img[oy + by, ox + ax]
            return dec16(p[:, 0], p[:, 1])
        return (f(a0, b0) * (1 - wx) + f(a1, b0) * wx) * (1 - wy) + (f(a0, b1) * (1 - wx) + f(a1, b1) * wx) * wy

    w = zz - k
    return lay(k) * (1 - w) + lay(k + 1) * w


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sun-el", type=float, help="sun elevation used for the baked light (deg)")
    ap.add_argument("--sun-az", type=float, help="sun azimuth: x = sin(az) cos(el), z = cos(az) cos(el)")
    ap.add_argument("--time", type=float, help="shape time in seconds (CLOUD_BK_TIME)")
    ap.add_argument("--soft-extra", type=float, default=0.02, help="added edge softness (the shader adds some with distance)")
    ap.add_argument("--lsteps", type=int, default=8)
    ap.add_argument("--l0", type=float, default=50.0, help="first light step (cloud units)")
    ap.add_argument("--lk", type=float, default=1.5, help="light step growth")
    ap.add_argument("--check", action="store_true", help="compare the atlas lookup with direct evaluation")
    a = ap.parse_args()

    D = read_defines(GLSL)
    N, NY, COLS = int(D["CLOUD_BK_N"]), int(D["CLOUD_BK_NY"]), int(D["CLOUD_BK_COLS"])
    LD, LL = int(D["CLOUD_BK_LAYER_D"]), int(D["CLOUD_BK_LAYER_L"])
    assert N * COLS == 512 and NY <= COLS * COLS, "layout: CLOUD_BK_N * CLOUD_BK_COLS must be 512 and NY <= COLS^2"
    el = math.radians(a.sun_el if a.sun_el is not None else D["CLOUD_BK_SUN_EL"])
    az = math.radians(a.sun_az if a.sun_az is not None else D["CLOUD_BK_SUN_AZ"])
    tb = a.time if a.time is not None else D["CLOUD_BK_TIME"]
    ld = np.array([math.sin(az) * math.cos(el), math.sin(el), math.cos(az) * math.cos(el)])
    assert ld[1] > 0.05, "sun must be above the horizon"

    tex = np.array(Image.open(TEX).convert("RGBA"))
    assert tex.shape[1] == 512 and tex.shape[0] >= 512 * (max(LD, LL) + 1)
    L = tex[WORLEY_LAYER * 512:(WORLEY_LAYER + 1) * 512, :, :3].astype(np.float64) / 255.0
    C = Cloud(D, L, tb, a.soft_extra)

    # voxel centres: slice l, row j (z), column i (x)
    l, j, i = np.meshgrid(np.arange(NY), np.arange(N), np.arange(N), indexing="ij")
    x = ((i.ravel() + 0.5) / N) * C.W
    z = ((j.ravel() + 0.5) / N) * C.W
    y = ((l.ravel() + 0.5) / NY) * C.thick
    hf = y / C.thick
    print(f"baking {NY} slices of {N}x{N}  (sun el={math.degrees(el):.0f} az={math.degrees(az):.0f}, t={tb}s)", flush=True)

    wx, wy, wz = C.warp(x, y, z)
    dens = C.body(x + wx, y + wy, z + wz, hf, C.soft)

    od = np.zeros_like(x)
    alive = np.ones_like(x, dtype=bool)
    sl, dist = a.l0, 0.0
    for _ in range(a.lsteps):
        px, py, pz = x + ld[0] * (dist + sl * 0.5), y + ld[1] * (dist + sl * 0.5), z + ld[2] * (dist + sl * 0.5)
        h = py / C.thick
        alive &= h <= 1.0
        d = C.body(px + wx, py + wy, pz + wz, h, C.soft + 0.1)
        od += np.where(alive, d * D["CLOUD_DENSITY"] * D["CLOUD_EXT"] * sl, 0.0)
        dist += sl
        sl *= a.lk
    tr = np.exp(-od)
    lt = 0.5 * (tr * 2.0) + 0.5 * (tr * (2.0 - np.exp(-od * 2.0)))
    light = np.clip(lt, 0.0, 2.0) / 2.0

    for name, vals, layer in (("density", dens, LD), ("light", light, LL)):
        hi, lo = enc16(vals)
        img = np.zeros((512, 512, 4), np.uint8)
        img[..., 3] = 255
        hi, lo = hi.reshape(NY, N, N), lo.reshape(NY, N, N)
        for s in range(NY):
            x0, y0 = (s % COLS) * N, (s // COLS) * N
            img[y0:y0 + N, x0:x0 + N, 0] = hi[s]
            img[y0:y0 + N, x0:x0 + N, 1] = lo[s]
        tex[layer * 512:(layer + 1) * 512] = img
        print(f"  {name:8s} -> layer {layer}   min {vals.min():.4f} max {vals.max():.4f} mean {vals.mean():.4f}")

    Image.fromarray(tex, "RGBA").save(TEX, optimize=True)
    print("wrote", TEX)

    if a.check:
        rng = np.random.default_rng(1)
        m = 4000
        cx, cz = rng.uniform(0, C.W, m), rng.uniform(0, C.W, m)
        cy = rng.uniform(0.05, 0.95, m) * C.thick
        bx, by, bz = C.warp(cx, cy, cz)
        ref = C.body(cx + bx, cy + by, cz + bz, cy / C.thick, C.soft)
        got = bk_sample(tex, D, cx, cy, cz, LD)
        e = np.abs(ref - got)
        print(f"check density: mean |err| {e.mean():.4f}  p99 {np.percentile(e, 99):.4f}  (atlas {N}px / {NY} slices, so edges soften)")
        # encoding round trip on the raw texels (must be exact to 1/65535)
        hi, lo = enc16(dens[:1000])
        print("check 16 bit round trip max err", np.abs(dec16(hi, lo) - np.clip(dens[:1000], 0, 1)).max())


if __name__ == "__main__":
    main()
