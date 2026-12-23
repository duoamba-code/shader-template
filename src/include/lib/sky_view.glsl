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
// Permukaan bumi di luar jarak render: Lambert biasa (tanpa pantulan cermin), diterangi matahari + langit
#define GROUND_ALBEDO 0.10           // rata-rata permukaan bumi; 0 = seperti HTML

vec3 atmGround(vec3 n, vec3 sd) {
    vec3 E = 10.0 * atmSunT(0.0, sd.y) * max(sd.y, 0.0) + skyIrradiance(sd);
    return GROUND_ALBEDO / PI * E;
}

vec3 calcSkyColor(vec3 dir) {
    float h = skyAltKm(), space = skySpaceness(h);
    vec3 n = normalize(dir);
    float dip = sqrt(h * (12720.0 + h)) / (6360.0 + h);
    // march yang sama dengan kabut jarak (atmAerial), sampai tak hingga
    vec3 T; float tg;
    // Di bawah horizon dipakai warna horizon ke arah yang sama, supaya tidak ada garis / pita tanah.
    // Di ketinggian luar angkasa (space = 1) arah asli tetap dipakai agar bumi terlihat.
    float y = mix(max(n.y, 0.0), n.y, step(0.5, space));
    vec2 hd = normalize(n.xz + vec2(1e-5, 0.0));
    vec3 nd = vec3(hd * sqrt(max(1.0 - y * y, 0.0)), y).xzy;
    vec3 c = atmosMarch(h, nd, gLig, 1e9, SPACE_STEPS, T, tg);
    if (tg >= 0.0) c += T * atmGround(nd, gLig) * (1.0 - space);
    float m = moonWeight(gLig);
    if (m > 0.0) {
        vec3 Tm;
        vec3 cm = atmosMarch(h, nd, -gLig, 1e9, SPACE_STEPS, Tm, tg);
        if (tg >= 0.0) cm += Tm * atmGround(nd, -gLig) * (1.0 - space);
        c += m * cm * ATM_MOON_TINT;
    }
    c += ATM_AIRGLOW * exp(-h / 20.0);
    // urutan sama dengan atmAerial(): hujan dulu, baru mist (mist sudah punya atmRain sendiri)
    c = atmRain(c, gWet * (1.0 - space));
    c = atmMist(c, nd, 1e9, h * 1000.0, 1.0);
#if ATM_STARS
    float aboveHorizon = smoothstep(0.0, 0.15, n.y + dip);
    float starVis = max(clamp(-gLig.y * 10.0, 0.0, 1.0), space);
    c += vec3(skyStars(n) * 0.5 * aboveHorizon * starVis * (1.0 - gWet * (1.0 - space)));
#endif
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
    return calcSkyColor(viewDir) + disc * atmMistPath(viewDir, 1e9, h * 1000.0).x * above * (1.0 - gWet * (1.0 - space));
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
