#!/usr/bin/env python3
"""Bake nebula HTML (volume asli) jadi tile 512x512: 64 irisan 64x64, RGB = sqrt(warna), A = debu.
Pakai: python tools/bake_nebula.py nebula_tile.png"""
import sys
import numpy as np
from PIL import Image
f32 = np.float32
def fr(x): return x - np.floor(x)
def hs(x, y, z):
    x, y, z = fr(x*f32(.1031)), fr(y*f32(.1031)), fr(z*f32(.1031))
    d = x*(z+f32(31.32)) + y*(y+f32(31.32)) + z*(x+f32(31.32))
    x, y, z = x+d, y+d, z+d
    return fr((x+y)*z)
def ns(p):
    i = [np.floor(a) for a in p]
    f = [a-b for a, b in zip(p, i)]
    f = [a*a*(3-2*a) for a in f]
    def h(a, b, c): return hs(i[0]+a, i[1]+b, i[2]+c)
    def mix(a, b, t): return a+(b-a)*t
    return mix(mix(mix(h(0,0,0), h(1,0,0), f[0]), mix(h(0,1,0), h(1,1,0), f[0]), f[1]),
               mix(mix(h(0,0,1), h(1,0,1), f[0]), mix(h(0,1,1), h(1,1,1), f[0]), f[1]), f[2])
def nxt(p, o): return [p[1]*f32(2.03)+f32(o), p[2]*f32(2.03)+f32(o), p[0]*f32(2.03)+f32(o)]
def fbm(p):
    s, a = 0, .5
    for _ in range(6):
        s += a*ns(p); p = nxt(p, 17.1); a *= .54
    return s/1.07
def rdg(p):
    s, a, g = 0, .5, 1
    for _ in range(6):
        n = (1-np.abs(2*ns(p)-1))**2
        s += a*n*g; g = np.clip(n*1.8, 0, 1); p = nxt(p, 11.3); a *= .55
    return s
def ss(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)
def mixc(c, col, t): return [a+(b-a)*t for a, b in zip(c, col)]
def volume(m):  # m = [x, y, z] dalam -1..1
    rho = np.sqrt(m[0]**2+m[1]**2+m[2]**2)
    w = [fbm([a*f32(1.7)+f32(o) for a in m])-.5 for o in (0, 5.2, 9.7)]
    q = [a+b*.75 for a, b in zip(m, w)]
    ax = np.array([.6, .7, -.4]); ax /= np.linalg.norm(ax)
    d = sum(a*f32(k) for a, k in zip(q, ax))
    st = [a-f32(k)*d*.72 for a, k in zip(q, ax)]
    awan = fbm([a*1.5+b for a, b in zip(st, w)])
    serat = np.clip(rdg([a*1.15+b*.8 for a, b in zip(st, w)])*1.25, 0, 1)
    zona = fbm([a*1.15+13 for a in q]); zona2 = fbm([a*1.4+41 for a in q])
    c = mixc([.2, .03, .028], [.9, .18, .04], ss(.4, .52, zona))
    c = mixc(c, [.95, .7, .36], ss(.53, .62, zona))
    c = mixc(c, [.2, .55, .56], ss(.5, .62, zona2))
    ruang = ss(.07, .22, rho)*(1-ss(.8, 1, rho))
    isi = (ss(.42, .66, awan)+.025+.14*ss(.2, .52, awan))*ruang
    c = [a*isi*(.45+1.6*serat**3) for a in c]
    x = serat**6*isi*ss(.5, .6, zona)*.4
    c = [a+b*x for a, b in zip(c, (1, .65, .3))]
    debu = ss(.54, .66, fbm([a*2.3+31 for a in q]))*ruang*ss(.38, .5, awan)
    return [np.sqrt(np.clip(a, 0, 1)) for a in c] + [debu]
# texel j di tile = posisi j/63 (ujung ke ujung), supersample 2x
g = np.arange(64, dtype=f32)
sub = (f32(-.25), f32(.25))
out = np.zeros((512, 512, 4), f32)
for k in range(64):
    acc = [0, 0, 0, 0]
    for dz in sub:
        for dy in sub:
            for dx in sub:
                x = (g+dx)/63*2-1; y = (g+dy)/63*2-1
                X, Y = np.meshgrid(x.astype(f32), y.astype(f32))
                Z = np.full_like(X, (k+dz)/63*2-1)
                acc = [a+b for a, b in zip(acc, volume([X, Y, Z]))]
    r, c = k//8*64, k % 8*64
    for i in range(4): out[r:r+64, c:c+64, i] = acc[i]/8
Image.fromarray((out*255+.5).astype(np.uint8), "RGBA").save(sys.argv[1])
