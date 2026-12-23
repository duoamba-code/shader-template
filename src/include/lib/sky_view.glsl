#ifndef SKY_VIEW_INCLUDED
#define SKY_VIEW_INCLUDED

// Langit baked: tile ke-4 (layer 3) textures/rand.png = sky_atlas.png.
// Hanya untuk pass yang mem-bind s_CausticsTexture.

#include "caustics_atlas.glsl"
#include "fog.glsl"

#define ATM_STARS 1              // 0 = tanpa bintang prosedural
#define SUN_DISC_BRIGHT 100.0
#define MOON_DISC_BRIGHT 0.72


float skyStars(vec3 rd) {
    float h = fract(sin(dot(floor(rd * 260.0), vec3(12.99, 78.23, 37.72))) * 43758.55);
    return step(0.998, h) * (h - 0.998) * 500.0;
}

// Radiansi langit (scene linear) untuk satu arah: matahari + bulan + airglow + bintang.
// Laut virtual di luar jarak render (permukaan planet setinggi laut): pantulan langit (Fresnel air) + warna dalam
#define OCEAN_ALBEDO vec3(0.006, 0.025, 0.045)

vec3 atmGround(vec3 n, vec3 sd) {
    float cosV = clamp(-n.y, 0.0, 1.0), F = 0.02 + 0.98 * pow(1.0 - cosV, 5.0);
    vec3 T; float tg;
    vec3 refl = atmosMarch(0.002, vec3(n.x, abs(n.y), n.z), sd, 1e9, 5, T, tg);
    vec3 E = 10.0 * atmSunT(0.0, sd.y) * max(sd.y, 0.0) + skyIrradiance(sd);
    return F * refl + (1.0 - F) * OCEAN_ALBEDO / PI * E;
}

vec3 calcSkyColor(vec3 dir) {
    float h = skyAltKm(), space = skySpaceness(h);
    vec3 n = normalize(dir);
    float dip = sqrt(h * (12720.0 + h)) / (6360.0 + h);
    // march yang sama dengan kabut jarak (atmAerial), sampai tak hingga
    vec3 T; float tg;
    vec3 c = atmosMarch(h, n, gLig, 1e9, SPACE_STEPS, T, tg);
    if (tg >= 0.0) c += T * atmGround(n, gLig) * (1.0 - space);
    float m = moonWeight(gLig);
    if (m > 0.0) {
        vec3 Tm;
        vec3 cm = atmosMarch(h, n, -gLig, 1e9, SPACE_STEPS, Tm, tg);
        if (tg >= 0.0) cm += Tm * atmGround(n, -gLig) * (1.0 - space);
        c += m * cm * ATM_MOON_TINT;
    }
    c += ATM_AIRGLOW * exp(-h / 20.0);
#if ATM_STARS
    float aboveHorizon = smoothstep(0.0, 0.15, n.y + dip);
    float starVis = max(clamp(-gLig.y * 10.0, 0.0, 1.0), space);
    c += vec3(skyStars(n) * 0.5 * aboveHorizon * starVis);
#endif
    c = atmRain(c, gWet * (1.0 - space));
    return c * SKY_BRIGHT;
}

// langit + cakram matahari / bulan (juga untuk jendela Snell dari bawah air)
vec3 calcOpenSkyColor(vec3 viewDir) {
    float h = skyAltKm(), space = skySpaceness(h);
    float c = dot(viewDir, gLig);
    float dip = sqrt(h * (12720.0 + h)) / (6360.0 + h);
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
