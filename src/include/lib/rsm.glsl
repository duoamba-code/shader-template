#ifndef RSM_INCLUDED
#define RSM_INCLUDED

// Pantulan cahaya matahari satu kali (RSM) berwarna, konsep seperti shader PC: sampel jarang yang berbeda di tiap piksel
// blok 4x4 (pass DirectionalLighting), lalu disatukan dengan blur bilateral 4x4 (pass SurfaceRadiance). 16 x 16 = 256
// sampel efektif, tanpa temporal. Sampel berpusat di penerima (bidang tegak lurus cahaya): tidak bergantung kamera.
#include "shadow.glsl"
#include "rsm_code.glsl"

#define RSM_ENABLED 1
#define RSM_STRENGTH 3.0        // 1 = fisik
#define RSM_RADIUS 7.0          // blok, diukur tegak lurus cahaya
#define RSM_SAMPLES 24          // per piksel (efektif x16 setelah blur 4x4)
#define RSM_MAX_DIST 48.0       // blok dari kamera
#define RSM_NEUTRAL 0.5         // albedo (gamma) untuk pemantul tanpa data warna
#define RSM_MIN_R2 1.0          // jarak minimum kuadrat (blok^2)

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

// hasil: radiansi pantul sebelum dikali albedo penerima (masih bernoise: wajib di-blur 4x4)
vec3 rsmIndirect(vec3 P, vec3 N, vec3 sunColor, vec2 fragCoord) {
    if (shadowsOff()) return vec3(0.0);
    float fade = 1.0 - smoothstep(0.7 * RSM_MAX_DIST, RSM_MAX_DIST, length(P));
    if (fade <= 0.0) return vec3(0.0);

    vec3 L = normalize(DirectionalLightSourceShadowDirection.xyz);
    float R = RSM_RADIUS;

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
    float blocksPerZ = 1.0 / max(length(vec3(m[0][2], m[1][2], m[2][2])), 1e-6);
    float scale = CascadesParameters[cascade].r;
    vec2 size = vec2(textureSize(s_ShadowCascades, 0).xy);
    // sumbu x / y shadow map dalam ruang dunia (TIDAK sejajar dengan T / B kisi)
    vec3 rowX = vec3(m[0][0], m[1][0], m[2][0]);
    vec3 rowY = vec3(m[0][1], m[1][1], m[2][1]);
    float lenX = max(length(rowX), 1e-6), lenY = max(length(rowY), 1e-6);
    vec3 axisX = rowX / lenX, axisY = rowY / lenY;
    float texelX = 2.0 / (lenX * scale * size.x);   // blok per texel
    float texelY = 2.0 / (lenY * scale * size.y);
    vec3 T = normalize(cross(abs(L.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), L));
    vec3 B = cross(L, T);
    vec3 mT = (m * vec4(T, 0.0)).xyz;
    vec3 mB = (m * vec4(B, 0.0)).xyz;

    ivec2 px = ivec2(fragCoord) & 3;
    int idx = px.x + px.y * 4;   // blok 4x4 mana pun memuat ke-16 indeks tepat sekali

    vec3 sum = vec3(0.0);
    for (int n = 0; n < RSM_SAMPLES; n++) {
            int k256 = n * 16 + idx;
            float xi = (float(k256) + 0.5) / float(RSM_SAMPLES * 16);
            float ang = float(k256) * 2.39996323;
            vec2 off = vec2(cos(ang), sin(ang)) * (xi * R);   // kerapatan ~1/r: dekat penerima rapat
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
            float du = (abs(du0) < abs(du1) ? du0 : du1) / texelX;
            float dv = (abs(dv0) < abs(dv1) ? dv0 : dv1) / texelY;
#if !TRANSPILE_TARGET__GLSL
            dv = -dv;   // baris texel berlawanan arah dengan sumbu y shadow map
#endif
            vec3 ne = normalize(L - axisX * clamp(du, -8.0, 8.0) - axisY * clamp(dv, -8.0, 8.0));
            // depth diinterpolasi bilinear tepat di titik q: kontinu antar texel (tanpa garis), dan bidang datar tetap sebidang
            vec2 fr = fract(uv * size - 0.5);
            float hq = mix(mix(h.w, h.z, fr.x), mix(h.x, h.y, fr.x), fr.y);
            vec3 v = T * off.x + B * off.y + L * hq;
            float r2 = max(dot(v, v), 1e-4);
            vec3 dir = v * inversesqrt(r2);
            float cosR = max(dot(N, dir) - 0.05, 0.0);
            float cosE = max(dot(ne, -dir) - 0.05, 0.0);
            float area = 2.0 * PI * R * R * xi / float(RSM_SAMPLES);
            float k = cosR * cosE * (1.0 - xi * xi) * area / (PI * max(r2, RSM_MIN_R2));
            if (k <= 1e-5) continue;
            sum += rsmAlbedo(d, i0) * k;
    }
    return sum * sunColor * (RSM_STRENGTH * fade);
}

#endif
