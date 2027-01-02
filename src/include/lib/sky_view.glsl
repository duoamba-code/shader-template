#ifndef SKY_VIEW_INCLUDED
#define SKY_VIEW_INCLUDED

// Langit baked: tile ke-4 (layer 3) textures/rand.png = sky_atlas.png.
// Hanya untuk pass yang mem-bind s_CausticsTexture.

#include "caustics_atlas.glsl"
#include "fog.glsl"

#define SKY_BELOW_ROUND 1.7       // pendar matahari di bawah horizon: besar = lebih pendek, 1 = lebih panjang
#define SKY_FLOOR_Y 0.025        // hanya gradasi paling bawah yang diangkat ke tinggi ini (-1 = mati)
#define ATM_STARS 1              // 0 = tanpa bintang prosedural
#define SUN_DISC_BRIGHT 100.0
#define MOON_DISC_BRIGHT 0.72


float skyStars(vec3 rd) {
    float h = fract(sin(dot(floor(rd * 260.0), vec3(12.99, 78.23, 37.72))) * 43758.55);
    return step(0.998, h) * (h - 0.998) * 500.0;
}

// Radiansi langit (scene linear) untuk satu arah: matahari + bulan + airglow + bintang.
// Permukaan bumi di luar jarak render: Lambert biasa (tanpa pantulan cermin), diterangi matahari + langit
#define GROUND_ALBEDO 0.0            // rata-rata permukaan bumi; 0 = seperti HTML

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
    // di bawah SKY_FLOOR_Y warna diambil dari pita itu; di atas SKY_FLOOR_Y + 0.02 persis seperti semula
    float lo = SKY_FLOOR_Y - dip, d = clamp(n.y - lo + 0.02, 0.0, 0.04);
    float liftY = n.y - lo >= 0.02 ? n.y : lo + d * d / 0.08;
    // ---- fix 279: DI BAWAH HORIZON (JANGAN DIPISAH LAGI) ---------------------------------------------------------
    // Aturan: panjang jalur, transmitansi, dan FASE harus memakai SATU arah yang sama (m3). Dulu jalurnya arah horizon
    // (ratusan km) tetapi fase Mie memakai arah asli: pendar matahari menjulur ke bawah seperti corong.
    // Jangan isi gPhaseRd di sini. Bentuk pendar diatur lewat sudut azimut m3: makin dalam = makin jauh dari matahari.
    vec2 hz = n.xz / max(length(n.xz), 1e-5);
    vec2 sz = gLig.xz / max(length(gLig.xz), 1e-5);
    float depth = max(lo - n.y, 0.0) * (1.0 - space);
    float ca = clamp(dot(hz, sz), -1.0, 1.0);
    if (depth > 0.0) {
        float az = acos(ca);
        float az2 = min(sqrt(az * az + SKY_BELOW_ROUND * SKY_BELOW_ROUND * depth * depth), max(az, 0.5 * PI));
        ca = cos(mix(az2, 0.5 * PI, smoothstep(0.0, 0.8, depth)));   // jauh di bawah: seragam, tidak ada kutub
    }
    vec2 side = vec2(-sz.y, sz.x);
    if (dot(hz, side) < 0.0) side = -side;
    hz = sz * ca + side * sqrt(max(1.0 - ca * ca, 0.0));
    float my = mix(liftY, n.y, space);
    vec3 m3 = vec3(hz.x * sqrt(max(1.0 - my * my, 0.0)), my, hz.y * sqrt(max(1.0 - my * my, 0.0)));
    vec3 c = atmosMarch(h, m3, gLig, 1e9, SPACE_STEPS, T, tg);
    vec3 mie = gMarchMie;   // fix 288: hanya matahari
    if (tg >= 0.0) c += T * atmGround(m3, gLig) * (1.0 - space);
    float m = moonWeight(gLig);
    if (m > 0.0) {
        vec3 Tm;
        vec3 cm = atmosMarch(h, m3, -gLig, 1e9, SPACE_STEPS, Tm, tg);
        if (tg >= 0.0) cm += Tm * atmGround(n, -gLig) * (1.0 - space);
        c += m * cm * ATM_MOON_TINT;
    }
    c += ATM_AIRGLOW * exp(-h / 20.0);
    c = atmMist(c, n, 1e9, h * 1000.0, 1.0);
    c = mix(coldAir(c, n.y), c, space);   // fix 287
#if ATM_STARS
    float aboveHorizon = smoothstep(0.0, 0.15, n.y + dip);
    float starVis = max(clamp(-gLig.y * 10.0, 0.0, 1.0), space);
    c += vec3(skyStars(n) * 0.5 * aboveHorizon * starVis);
#endif
    c = atmRain(c, gWet * (1.0 - space));
    gSkyMie = mix(coldAir(mie, n.y), mie, space) * (SKY_BRIGHT * (1.0 - gWet));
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
