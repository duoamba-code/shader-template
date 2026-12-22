#ifndef SKY_VIEW_INCLUDED
#define SKY_VIEW_INCLUDED

// Langit baked: tile ke-4 (layer 3) textures/rand.png = sky_atlas.png.
// Hanya untuk pass yang mem-bind s_CausticsTexture.

#include "caustics_atlas.glsl"
#include "fog.glsl"

#define SKY_LAYER 3
#define ATM_STARS 1              // 0 = tanpa bintang prosedural
#define SUN_DISC_BRIGHT 100.0
#define MOON_DISC_BRIGHT 0.72

const vec3 SKY_MAX_R = vec3(6.31509, 8.21762, 8.99229);
const vec3 SKY_MAX_M = vec3(6.5747, 4.82264, 2.79634);

// bilinear manual: tidak bergantung pada sampler state tekstur caustics
vec3 skyTexel(vec2 px) {
    vec2 p = px - 0.5;
    vec2 f = fract(p);
    ivec2 a = clamp(ivec2(floor(p)), ivec2(0), ivec2(511));
    ivec2 b = min(a + 1, ivec2(511));
    vec3 c00 = texelFetch(s_CausticsTexture, ivec3(a, SKY_LAYER), 0).rgb;
    vec3 c10 = texelFetch(s_CausticsTexture, ivec3(b.x, a.y, SKY_LAYER), 0).rgb;
    vec3 c01 = texelFetch(s_CausticsTexture, ivec3(a.x, b.y, SKY_LAYER), 0).rgb;
    vec3 c11 = texelFetch(s_CausticsTexture, ivec3(b, SKY_LAYER), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}
vec3 skyDec(vec3 e, vec3 m) { return e * e * e * m; }

// radiansi HDR linear (matahari = 10), dari sky_lut_bedrock.glsl
vec3 skyColor(vec3 rd, vec3 sunDir, float altM) {
    float h = clamp(altM, 1.0, 10000.0), R = 6360000.0;
    float eh = -atan(sqrt(h * (2.0 * R + h)) / R);
    vec2 a = rd.xz, b = sunDir.xz;
    float az = atan(abs(a.x * b.y - a.y * b.x), dot(a, b) + 1e-7);
    float el = atan(rd.y, length(a));
    float se = atan(sunDir.y, length(b));
    vec2 t = vec2(0.5) + vec2(az / PI * 3.0, skyMap(el - eh, 0.5 * PI - eh, 0.5 * PI + eh) * 63.0);
    float s = skyMap(se, 0.5 * PI, 0.2) * 47.0, k = pow(h / 10000.0, 0.25) * 7.0;
    float s0 = min(floor(s), 46.0), k0 = min(floor(k), 6.0);
    vec3 r = vec3(0.0), m = vec3(0.0);
    for (int j = 0; j < 2; j++) {
        for (int i = 0; i < 2; i++) {
            float w = (i == 0 ? 1.0 - (s - s0) : s - s0) * (j == 0 ? 1.0 - (k - k0) : k - k0);
            vec2 px = t + vec2((s0 + float(i)) * 4.0, (k0 + float(j)) * 64.0);
            r += w * skyDec(skyTexel(px), SKY_MAX_R);
            m += w * skyDec(skyTexel(px + vec2(192.0, 0.0)), SKY_MAX_M);
        }
    }
    float mu = dot(rd, sunDir), g = 0.9076, g2 = g * g;
    float pR = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    float pM = (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * g * mu, 1.5));
    return r * pR + m * pM;
}

// ---- Ketinggian kamera sampai luar angkasa -----------------------------------------------------------------------------
#define SKY_SPACE 1                  // 0 = langit selalu dari 50 m
#define SPACE_START_Y 320.0          // di bawah Y ini langit = permukaan bumi
#define SPACE_METERS_PER_BLOCK 100.0 // di atas itu 1 blok = 100 m: Y 420 = 10 km, Y 1320 = 100 km
#define SPACE_MAX_KM 1000.0

float skyAltKm() {
    float h = SKY_ALTITUDE * 0.001;
#if SKY_SPACE
    h += max(-WorldOrigin.y - SPACE_START_Y, 0.0) * SPACE_METERS_PER_BLOCK * 0.001;
#endif
    return min(h, SPACE_MAX_KM);
}
// 0 = di dalam atmosfer bawah, 1 = di atasnya (bintang di siang hari, hujan tidak berlaku)
float skySpaceness(float hKm) { return smoothstep(12.0, 80.0, hKm); }

// Port sky_planet.glsl (bedrock_atmos_lut): hamburan tunggal di bola, satuan km.
vec3 spaceTrans(float h, float mu) {
    vec3 t = skyTexel(vec2(384.5 + clamp((mu + 0.4) / 1.4, 0.0, 1.0) * 127.0, sqrt(clamp(h / 100.0, 0.0, 1.0)) * 63.0 + 0.5));
    return t * t * t;
}
vec2 camSphere(float h, float rdy, float H) {
    float b = (6360.0 + h) * rdy, d = b * b - (h - H) * (12720.0 + h + H);
    if (d < 0.0) return vec2(1e9, -1e9);
    d = sqrt(d);
    return vec2(-b - d, -b + d);
}
#define SPACE_STEPS 8
vec3 planetScatter(float hKm, vec3 rd, vec3 sd) {
    vec3 ro = vec3(0.0, 6360.0 + hKm, 0.0);
    vec2 a = camSphere(hKm, rd.y, 100.0), g = camSphere(hKm, rd.y, 0.0);
    float t0 = max(a.x, 0.0), t1 = a.y;
    if (g.x > 0.0 && g.x < g.y) t1 = g.x;
    if (t1 <= t0) return vec3(0.0);
    float tc = clamp(-dot(ro, rd), t0, t1);
    vec3 T = vec3(1.0), sR = vec3(0.0), sM = vec3(0.0);
    for (int s = 0; s < 2; s++) {
        float end = s == 0 ? t0 : t1, len = end - tc;
        if (abs(len) < 1e-4) continue;
        vec3 part = vec3(1.0), pr = vec3(0.0), pm = vec3(0.0);
        for (int i = 0; i < SPACE_STEPS; i++) {
            int k = s == 0 ? SPACE_STEPS - 1 - i : i;
            float f0 = float(k) / float(SPACE_STEPS), f1 = float(k + 1) / float(SPACE_STEPS);
            float ta = tc + len * 0.5 * (f0 * f0 + f1 * f1), dt = abs(len) * (f1 * f1 - f0 * f0);
            vec3 p = ro + rd * ta;
            float r = length(p), h = max(r - 6360.0, 0.0);
            float dR = exp(-h / 8.0), dM = exp(-h / 1.836), dO = max(0.0, 1.0 - abs(h - 25.0) / 15.0);
            vec3 e = (vec3(36.888, 85.86, 210.516) * dR + vec3(146.916 * dM) + vec3(4.134, 11.96316, 0.5406) * dO) / 6360.0;
            vec3 st = exp(-e * dt), w = part * (1.0 - st) / max(e, vec3(1e-7)) * spaceTrans(h, dot(p, sd) / r);
            pr += w * dR;
            pm += w * dM;
            part *= st;
        }
        if (s == 0) { sR += pr; sM += pm; T = part; }
        else { sR += T * pr; sM += T * pm; T *= part; }
    }
    float mu = dot(rd, sd), g2 = 0.9076 * 0.9076;
    float pR = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    float pM = (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * 0.9076 * mu, 1.5));
    return 10.0 * (sR * vec3(36.888, 85.86, 210.516) * pR + sM * 133.56 * pM) / 6360.0;
}
// atlas sampai 6 km, march bola di atas 10 km, dicampur di antaranya (low = arah yang dijepit di horizon, rd = arah asli)
vec3 skyAt(vec3 low, vec3 rd, vec3 sd, float hKm) {
    float w = smoothstep(6.0, 10.0, hKm);
    vec3 c = vec3(0.0);
    if (w < 1.0) c += (1.0 - w) * skyColor(low, sd, hKm * 1000.0);
    if (w > 0.0) c += w * planetScatter(hKm, rd, sd);
    return c;
}

float skyStars(vec3 rd) {
    float h = fract(sin(dot(floor(rd * 260.0), vec3(12.99, 78.23, 37.72))) * 43758.55);
    return step(0.998, h) * (h - 0.998) * 500.0;
}

// Radiansi langit (scene linear) untuk satu arah: matahari + bulan + airglow + bintang.
vec3 calcSkyColor(vec3 dir) {
    float h = skyAltKm(), space = skySpaceness(h);
    vec3 n = normalize(dir);
    // di bawah horizon = warna horizon; di ketinggian horizon turun (planet terlihat melengkung)
    float dip = sqrt(h * (12720.0 + h)) / (6360.0 + h);
    float lowY = 0.002 - dip * smoothstep(0.1, 1.0, h);
    vec3 low = normalize(vec3(n.x, max(n.y, lowY), n.z));
    vec3 c = vec3(0.0);
    float day = sunFade(gLig);
    // di luar atmosfer bayangan bumi dihitung oleh march, bukan oleh sunFade permukaan
    day = mix(day, 1.0, space);
    if (day > 0.0) c += day * skyAt(low, n, gLig, h);
    float m = moonWeight(gLig);
    if (m > 0.0) c += m * skyAt(low, n, -gLig, h) * ATM_MOON_TINT;
    c += vec3(0.0015, 0.0024, 0.0042) * exp(-h / 20.0);
#if ATM_STARS
    float aboveHorizon = smoothstep(0.0, 0.15, n.y + dip * smoothstep(0.1, 1.0, h));
    float starVis = max(clamp(-gLig.y * 10.0, 0.0, 1.0), space);
    c += vec3(skyStars(n) * 0.5 * aboveHorizon * starVis);
#endif
    c = mix(c, vec3(luminance(c)) * 0.5, gWet * (1.0 - space));
    return c * SKY_BRIGHT;
}

// langit + cakram matahari / bulan (juga untuk jendela Snell dari bawah air)
vec3 calcOpenSkyColor(vec3 viewDir) {
    float h = skyAltKm(), space = skySpaceness(h);
    float c = dot(viewDir, gLig);
    float dip = sqrt(h * (12720.0 + h)) / (6360.0 + h) * smoothstep(0.1, 1.0, h);
    float above = smoothstep(-0.01, 0.01, viewDir.y + dip);
    float sunMask = c > 0.0 ? 1.0 - smoothstep(0.0044, 0.0050, length(cross(viewDir, gLig))) : 0.0;
    vec3 sunT = skySunTrans(gLig);
    if (space > 0.0 && sunMask > 0.0) sunT = mix(sunT, spaceTrans(h, viewDir.y), space);
    float moonVis = max(clamp(-gLig.y * 10.0, 0.0, 1.0), space);
    vec3 disc = sunT * SUN_DISC_BRIGHT * sunMask
        + ATM_MOON_TINT * MOON_DISC_BRIGHT * (c < 0.0 ? 1.0 - smoothstep(0.0074, 0.0086, length(cross(viewDir, gLig))) : 0.0) * moonVis;
    return calcSkyColor(viewDir) + disc * above * (1.0 - gWet * (1.0 - space));
}

vec3 calcSkyOrFogColor(vec3 viewDir) {
    if (isUnderwaterFog()) return waterFogColor(viewDir);
    return calcOpenSkyColor(viewDir);
}

// warna langit untuk pantulan
vec3 calcAerialColor(vec3 viewDir) {
    if (isUnderwaterFog()) return waterFogColor(viewDir);
    return hdrLimit(calcSkyColor(viewDir), HDR_REFL_MAX);
}

#endif
