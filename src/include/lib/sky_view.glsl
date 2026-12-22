#ifndef SKY_VIEW_INCLUDED
#define SKY_VIEW_INCLUDED

// Langit baked: tile ke-4 (layer 3) textures/rand.png = sky_atlas.png.
// Hanya untuk pass yang mem-bind s_CausticsTexture.

#include "caustics_atlas.glsl"
#include "fog.glsl"

#define SKY_LAYER 3
#define ATM_STARS 1              // 0 = tanpa bintang prosedural
#define SUN_DISC_BRIGHT 30.0
#define MOON_DISC_BRIGHT 2.0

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

float skyStars(vec3 rd) {
    float h = fract(sin(dot(floor(rd * 260.0), vec3(12.99, 78.23, 37.72))) * 43758.55);
    return step(0.998, h) * smoothstep(0.0, 0.15, rd.y) * (h - 0.998) * 500.0;
}

// Radiansi langit (scene linear) untuk satu arah: matahari + bulan + airglow + bintang.
vec3 calcSkyColor(vec3 dir) {
    vec3 rd = normalize(vec3(dir.x, max(dir.y, 0.002), dir.z));   // di bawah horizon = warna horizon
    vec3 c = vec3(0.0);
    float day = sunFade(gLig);
    if (day > 0.0) c += day * skyColor(rd, gLig, SKY_ALTITUDE);
    float m = moonWeight(gLig);
    if (m > 0.0) c += m * skyColor(rd, -gLig, SKY_ALTITUDE) * ATM_MOON_TINT;
    c += vec3(0.00025, 0.0004, 0.0007);
#if ATM_STARS
    c += vec3(skyStars(rd) * 0.5 * clamp(-gLig.y * 10.0, 0.0, 1.0));
#endif
    c = mix(c, vec3(luminance(c)) * 0.5, gWet);
    return c * SKY_BRIGHT;
}

// langit + cakram matahari / bulan (juga untuk jendela Snell dari bawah air)
vec3 calcOpenSkyColor(vec3 viewDir) {
    float c = dot(viewDir, gLig);
    float above = smoothstep(-0.01, 0.01, viewDir.y);
    vec3 disc = skySunTrans(gLig) * SUN_DISC_BRIGHT * smoothstep(0.99950, 0.99970, c)
        + ATM_MOON_TINT * MOON_DISC_BRIGHT * smoothstep(0.99965, 0.99978, -c)
            * clamp(-gLig.y * 10.0, 0.0, 1.0);
    return calcSkyColor(viewDir) + disc * above * (1.0 - gWet);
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
