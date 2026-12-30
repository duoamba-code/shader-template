#ifndef NEBULA_INCLUDED
#define NEBULA_INCLUDED
// Nebula End: volume 3D yang bisa ditembus, menempel di dunia, pusat X=0 Z=0.
// Data: layer NEB_LAYER textures/rand.png (tools/bake_nebula.py). Detail: Worley awan (CLOUD_LAYER).
#include "caustics_atlas.glsl"

#define NEBULA_ENABLED 1
#define NEB_LAYER 8
#define NEB_Y 60.0             // tinggi pusat (blok)
#define NEB_R vec3(2500.0, 1700.0, 2500.0)   // setengah ukuran (blok)
#define NEB_STEPS 28
#define NEB_GLOW 0.25          // terang gas (linear, sebelum eksposur)
#define NEB_DENSITY 1.0
#define NEB_STARS 1
#define NEB_STAR_GLOW 1.0

// textureGather seperti awan: 4 texel satu kanal per panggilan, bilinear manual (tidak bergantung sampler)
vec4 nebTile(vec2 px, int layer) {
    vec2 st = px - 0.5, i = floor(st), f = st - i;
    vec3 uv = vec3((i + 1.0) / 512.0, float(layer));
    return vec4(clBil(textureGather(s_CausticsTexture, uv, 0), f), clBil(textureGather(s_CausticsTexture, uv, 1), f),
                clBil(textureGather(s_CausticsTexture, uv, 2), f), clBil(textureGather(s_CausticsTexture, uv, 3), f));
}
// versi RGB untuk noise (tanpa alpha, hemat 1 panggilan)
vec3 nebTile3(vec2 px, int layer) {
    vec2 st = px - 0.5, i = floor(st), f = st - i;
    vec3 uv = vec3((i + 1.0) / 512.0, float(layer));
    return vec3(clBil(textureGather(s_CausticsTexture, uv, 0), f), clBil(textureGather(s_CausticsTexture, uv, 1), f),
                clBil(textureGather(s_CausticsTexture, uv, 2), f));
}

// p 0..1, dijepit (volume tidak berulang)
vec4 nebVol(vec3 p) {
    p = clamp(p, 0.0, 1.0) * 63.0;
    float k = min(floor(p.z), 62.0);
    vec2 a = vec2(mod(k, 8.0), floor(k / 8.0)) * 64.0;
    vec2 b = vec2(mod(k + 1.0, 8.0), floor((k + 1.0) / 8.0)) * 64.0;
    return mix(nebTile(a + p.xy + 0.5, NEB_LAYER), nebTile(b + p.xy + 0.5, NEB_LAYER), p.z - k);
}

// Worley 3D milik awan: berulang, petak 64 (1 tepi + 62 isi)
vec3 nebNoise(vec3 p) {
    p = fract(p);
    float z = p.z * 64.0, k = floor(z), n = mod(k + 1.0, 64.0);
    vec2 a = vec2(mod(k, 8.0), floor(k / 8.0)) * 64.0 + 1.0;
    vec2 b = vec2(mod(n, 8.0), floor(n / 8.0)) * 64.0 + 1.0;
    int l = int(CLOUD_LAYER);
    return mix(nebTile3(a + p.xy * 62.0, l), nebTile3(b + p.xy * 62.0, l), z - k);
}

vec3 nebHash(vec3 p) {
    p = fract(p * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yxx) * p.zyx);
}

// bintang di posisi dunia tetap: telusuri sel 3D yang dilewati sinar (DDA)
vec3 nebStars(vec3 ro, vec3 rd, float tMax, float Tend, float tEnd) {
    const float S = 160.0;
    vec3 rds = mix(vec3(1e-5), rd, step(vec3(1e-5), abs(rd)));
    vec3 cell = floor(ro / S), stp = sign(rds), dt = abs(S / rds);
    vec3 side = ((cell + max(stp, 0.0)) * S - ro) / rds;
    vec3 sum = vec3(0.0);
    float tIn = 0.0;   // jarak sinar saat masuk sel
    for (int i = 0; i < 40; i++) {
        // fix 269: bintang di sel ini dan seterusnya pasti lewat tMax (280 > diagonal sel)
        if (tIn > tMax + 280.0) break;
        vec3 h = nebHash(cell);
        if (h.x > 0.45) {   // fix 269: posisi hanya dihitung untuk sel yang berbintang
            vec3 pos = (cell + 0.2 + 0.6 * nebHash(cell + 19.7)) * S;
            float t = dot(pos - ro, rd);
            vec3 q = (pos - vec3(0.0, NEB_Y, 0.0)) / NEB_R;
            if (t > 16.0 && t < tMax && dot(q, q) < 1.0 && length(pos.xz) > 250.0) {
                float a = length(pos - ro - rd * t) / t / 0.0016;    // jarak sudut
                float lum = pow(h.z, 6.0) * 12.0 + 0.25;              // sedikit yang terang
                float flux = lum / max(t * t * 1e-6, 0.08);
                vec3 tint = mix(vec3(1.0, 0.55, 0.3), vec3(0.45, 0.62, 1.0), h.y);
                float trans = pow(max(Tend, 0.02), clamp(t / max(tEnd, 1.0), 0.0, 1.0));
                sum += tint * min(pow(flux, 0.4), 2.5) * exp(-a * a) * trans;
            }
        }
        vec3 m = step(side, min(side.yzx, side.zxy));
        tIn = min(side.x, min(side.y, side.z));
        side += m * dt; cell += m * stp;
    }
    return sum * NEB_STAR_GLOW;
}

// bg = warna di belakang (linear), camPos = posisi dunia kamera, maxDist = jarak geometri
vec3 applyNebula(vec3 bg, vec3 camPos, vec3 rd, float maxDist, vec2 fragCoord, vec2 jitter, float time) {
    vec3 o = (camPos - vec3(0.0, NEB_Y, 0.0)) / NEB_R, d = rd / NEB_R;
    float A = dot(d, d), B = dot(o, d), disc = B * B - A * (dot(o, o) - 1.0);
    if (disc <= 0.0) return bg;
    float t0 = max((-B - sqrt(disc)) / A, 0.0), t1 = min((-B + sqrt(disc)) / A, maxDist);
    if (t1 <= t0) return bg;
    float jit = fract(52.9829189 * fract(dot(fragCoord + jitter * 4096.0, vec2(0.06711056, 0.00583715))));
    vec3 col = vec3(0.0), T = vec3(1.0);
    float prev = t0;
    for (int i = 0; i < NEB_STEPS; i++) {
        // langkah rapat di dekat kamera, renggang di jauh
        float e = float(i + 1) / float(NEB_STEPS);
        float next = mix(t0, t1, pow(e, 1.6));
        float ds = next - prev, t = prev + ds * jit;
        prev = next;
        vec3 x = camPos + rd * t;
        vec3 mm = (x - vec3(0.0, NEB_Y, 0.0)) / NEB_R;
        vec3 w = nebNoise(x / 620.0 + vec3(time * 0.004, 0.0, time * 0.002));
        mm += 0.014 * sin(mm.yzx * 11.0 + time * 0.2 + w * 4.0);
        vec4 s = nebVol(mm * 0.5 + 0.5 + (w - 0.55) * 0.02);
        if (s.r + s.g + s.b + s.a > 0.004) {
            vec3 u = nebNoise(x / 190.0 + w * 0.5 + vec3(0.0, time * 0.006, 0.0));
            float ridge = 1.0 - abs(2.0 * u.g - 1.0);
            float detail = 0.25 + 1.1 * smoothstep(0.3, 0.75, u.r) + 1.6 * ridge * ridge * ridge * ridge;
            col += T * s.rgb * s.rgb * detail * ds * 0.0036;
            T *= exp(-s.a * ds * 0.011 * NEB_DENSITY * vec3(0.75, 1.0, 1.3));
            if (T.r < 0.02) break;
        }
    }
    vec3 disp = 1.0 - exp(-col * 1.35);                 // sama dengan versi HTML
    vec3 gas = pow(disp, vec3(2.2)) * NEB_GLOW;
    vec3 outC = bg * T + gas;
#if NEB_STARS
    outC += nebStars(camPos, rd, min(maxDist, 3000.0), dot(T, vec3(0.333)), t1) * NEB_GLOW * 2.0;
#endif
    return outC;
}
#endif
