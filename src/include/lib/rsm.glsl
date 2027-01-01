#ifndef RSM_INCLUDED
#define RSM_INCLUDED

// Pantulan cahaya matahari satu kali (RSM) berwarna. Tanpa noise dan tanpa temporal: titik sampel berada di kisi
// yang menempel di dunia (bidang tegak lurus cahaya) dengan jendela halus, jadi hasilnya mulus tanpa blur.
#include "shadow.glsl"
#include "rsm_code.glsl"

#define RSM_ENABLED 1
#define RSM_STRENGTH 2.0        // 1 = fisik
#define RSM_SPACING 1.5         // jarak titik sampel (blok)
#define RSM_HALF 3              // 3 = 6x6 (radius 4.5 blok), 2 = 4x4 (radius 3 blok, lebih ringan)
#define RSM_MAX_DIST 48.0       // blok dari kamera
#define RSM_NEUTRAL 0.5         // albedo (gamma) untuk pemantul tanpa data warna
#define RSM_MIN_R2 1.5          // jarak minimum kuadrat (blok^2): meredam gelombang di kaki tembok

// warna 4 texel gather; urutan komponen: x=(0,1) y=(1,1) z=(1,0) w=(0,0)
vec3 rsmAlbedo(vec4 d, ivec2 i0) {
    vec3 sum = vec3(0.0);
    vec3 cnt = vec3(0.0);
    for (int k = 0; k < 4; k++) {
        ivec2 p = i0 + ivec2(k == 1 || k == 2 ? 1 : 0, k < 2 ? 1 : 0);
        int v = rsmDecode(d[k], p);
        if (v < 0) continue;
        int ch = (p.x + 2 * p.y) % 3;
        sum[ch] += float(v) / 31.0;
        cnt[ch] += 1.0;
    }
    bool ok = dot(cnt, vec3(1.0)) > 3.5;   // keempat texel harus sah (cek hanya 2 bit)
    return toLinear(ok ? sum / max(cnt, vec3(1.0)) : vec3(RSM_NEUTRAL));
}

// hasil: radiansi pantul sebelum dikali albedo penerima
vec3 rsmIndirect(vec3 P, vec3 N, vec3 sunColor) {
    if (shadowsOff()) return vec3(0.0);
    float fade = 1.0 - smoothstep(0.7 * RSM_MAX_DIST, RSM_MAX_DIST, length(P));
    if (fade <= 0.0) return vec3(0.0);

    vec3 L = normalize(DirectionalLightSourceShadowDirection.xyz);
    vec3 T = normalize(cross(abs(L.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), L));
    vec3 B = cross(L, T);
    float R = RSM_SPACING * float(RSM_HALF);

    // cascade terdekat yang memuat seluruh jendela sampel
    int cascade = -1;
    int setBase = 0;
    int numSets = int(dot(clamp(CascadesPerSet, 0.0, 1.0), vec4(1.0)));
    for (int s = 0; s < numSets && cascade < 0; s++) {
        int setEnd = min(setBase + int(CascadesPerSet[s]), 8);
        for (int c = setBase; c < setEnd; c++) {
            mat4 m = CascadesShadowProj[c];
            vec3 pp = (m * vec4(P, 1.0)).xyz;
            float margin = R * length(vec3(m[0][0], m[1][0], m[2][0]));
            if (max(abs(pp.x), abs(pp.y)) < 1.0 - margin && abs(pp.z) < 1.0) { cascade = c; break; }
        }
        setBase = setEnd;
    }
    if (cascade < 0) return vec3(0.0);

    mat4 m = CascadesShadowProj[cascade];
    vec3 p0 = (m * vec4(P, 1.0)).xyz;
    vec3 mT = (m * vec4(T, 0.0)).xyz;
    vec3 mB = (m * vec4(B, 0.0)).xyz;
    float blocksPerZ = 1.0 / max(length(vec3(m[0][2], m[1][2], m[2][2])), 1e-6);
    float scale = CascadesParameters[cascade].r;
    vec2 size = vec2(textureSize(s_ShadowCascades, 0).xy);
    float texel = 2.0 / max(length(vec3(m[0][0], m[1][0], m[2][0])) * scale * size.x, 1e-6);   // blok per texel

    // kisi menempel di dunia (periode 64 blok supaya presisi dan stabil saat matahari bergerak)
    vec3 anchored = P + mod(-WorldOrigin.xyz, 64.0);
    vec2 g = vec2(dot(anchored, T), dot(anchored, B)) / RSM_SPACING;
    vec2 gBase = floor(g);
    vec2 gFrac = g - gBase;
    float area = RSM_SPACING * RSM_SPACING;

    vec3 sum = vec3(0.0);
    for (int j = 1 - RSM_HALF; j <= RSM_HALF; j++) {
        for (int i = 1 - RSM_HALF; i <= RSM_HALF; i++) {
            vec2 off = (vec2(float(i), float(j)) - gFrac) * RSM_SPACING;
            float window = 1.0 - dot(off, off) / (R * R);
            if (window <= 0.0) continue;
            vec3 q = p0 + mT * off.x + mB * off.y;
            if (max(abs(q.x), abs(q.y)) >= 1.0) continue;
#if TRANSPILE_TARGET__GLSL
            vec2 uv = (q.xy * 0.5 + 0.5) * scale;
            uv.y += 1.0 - scale;
#else
            vec2 uv = (vec2(q.x, -q.y) * 0.5 + 0.5) * scale;
#endif
            ivec2 i0 = ivec2(floor(uv * size - 0.5));
            vec4 d = textureGather(s_ShadowCascades, vec3((vec2(i0) + 1.0) / size, float(cascade)), 0);
            if (max(max(d.x, d.y), max(d.z, d.w)) >= 0.99999) continue;   // tidak ada benda
#if TRANSPILE_TARGET__GLSL
            vec4 h = (q.z - (d * 2.0 - 1.0)) * blocksPerZ;   // tinggi ke arah cahaya, relatif titik q
#else
            vec4 h = (q.z - d) * blocksPerZ;
#endif
            // kemiringan permukaan pemantul: pilih selisih terkecil supaya tepi blok tidak merusak normal
            float du0 = h.z - h.w, du1 = h.y - h.x;
            float dv0 = h.x - h.w, dv1 = h.y - h.z;
            float du = (abs(du0) < abs(du1) ? du0 : du1) / texel;
            float dv = (abs(dv0) < abs(dv1) ? dv0 : dv1) / texel;
#if !TRANSPILE_TARGET__GLSL
            dv = -dv;   // baris texel berlawanan arah dengan B
#endif
            vec3 ne = normalize(L - T * clamp(du, -8.0, 8.0) - B * clamp(dv, -8.0, 8.0));
            vec3 v = T * off.x + B * off.y + L * (dot(h, vec4(1.0)) * 0.25);
            float r2 = max(dot(v, v), 1e-4);
            vec3 dir = v * inversesqrt(r2);
            float cosR = max(dot(N, dir) - 0.08, 0.0);
            float cosE = max(dot(ne, -dir) - 0.08, 0.0);
            float k = cosR * cosE * window * window * area / (PI * max(r2, RSM_MIN_R2) + area);
            if (k <= 1e-4) continue;
            sum += rsmAlbedo(d, i0) * k;
        }
    }
    return sum * sunColor * (RSM_STRENGTH * fade);
}

#endif
