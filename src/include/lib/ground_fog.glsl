#ifndef GROUND_FOG_INCLUDED
#define GROUND_FOG_INCLUDED
// Dipakai deferred (medan, langit) dan forward (kaca). Include SESUDAH clouds.glsl dan sky_view.glsl.
// Pass yang meng-include harus sudah punya uniform SubPixelOffset dan CameraLightIntensity.
#include "volumetric_rays.glsl"
#include "shelter.glsl"

// ---- fix 256: ground fog. Dari simulasi HTML; fix 257: noise = Worley 3D awan (clWorley) ----
#define GFOG_ENABLED 1
#if GFOG_ENABLED
#define GFOG_DENSITY 0.022     // fix 258: lebih tipis (dulu 0.04335)
#define GFOG_NEAR_MIN 0.25     // porsi kabut tepat di dekat kamera
#define GFOG_NEAR_DIST 64.0    // blok: kabut penuh mulai dari sini
#define GFOG_SKY_MATCH 0.6     // 0 = warna kabut sendiri, 1 = sama dengan warna haze langit
#define GFOG_BASE_Y 64.0       // Y dunia: di bawah ini kabut penuh
#define GFOG_FALLOFF 6.0       // blok: tinggi skala
#define GFOG_VAR 0.8525        // 0 = rata, 1 = penuh variasi noise
#define GFOG_PERIOD 128.0      // blok: panjang ulang Worley (besar = gumpalan besar)
#define GFOG_SPEED 1.0
#define GFOG_SUN 1.0
#define GFOG_AMB 0.6105
#define GFOG_G 0.65
#define GFOG_RAIN 0.015
#define GFOG_MAX_DIST 256.0    // panjang jalur maksimum, dihitung dari titik masuk lapisan
#define GFOG_STEPS 14
#define GFOG_SHADE 0.06        // sisa kabut di udara teduh
#define GFOG_CUT 0.0183        // exp(-4): puncak lapisan = BASE + 4 x FALLOFF, turun mulus ke nol

float gfProfile(float y) {
    return max(exp(-max(y - GFOG_BASE_Y, 0.0) / GFOG_FALLOFF) - GFOG_CUT, 0.0) / (1.0 - GFOG_CUT);
}
float gfDensity(vec3 w, float h, float detail) {
    if (detail <= 0.0) return h;          // jauh / langkah panjang: rata, tanpa noise
    vec3 q = w + vec3(0.9, 0.0, 0.4) * clTime() * GFOG_SPEED;
    q.xz += 5.0 * sin(q.zx * 0.021);      // memecah pola berulang
    float n = clWorley(q, GFOG_PERIOD).r; // skala sama di x, y, z: gumpalan tidak gepeng
    float lift = (1.0 - h) * 0.18;        // makin tinggi makin terkikis: puncak berserabut
    return h * mix(1.0, smoothstep(0.25 + lift, 0.75 + lift, n) * 2.0, GFOG_VAR * detail);
}
vec3 groundFog(vec3 color, vec3 rd, float d, float noiseAmt, vec2 fragCoord) {
    float open = 1.0 - volIndoor();   // tidak ada kabut tanah di ruangan / gua
    if (open <= 0.0) return color;
    float camY = -WorldOrigin.y, top = GFOG_BASE_Y + GFOG_FALLOFF * 4.0;
    float t0 = 0.0, t1 = d;
    if (camY > top) {
        if (rd.y >= -1e-4) return color;
        t0 = (top - camY) / rd.y;
    } else if (rd.y > 1e-4) {
        t1 = min(t1, (top - camY) / rd.y);
    }
    t1 = min(t1, t0 + GFOG_MAX_DIST);     // dari titik masuk: tidak ada batas bulat di sekitar pemain
    if (t1 <= t0) return color;

    bool moon = gLig.y < 0.0;
    vec3 ld = moon ? -gLig : gLig;
    vec3 sunC = 10.0 * skySunTrans(ld) * smoothstep(0.0, 0.1, ld.y) * (moon ? ATM_MOON_TINT * 0.024 : vec3(1.0)) * (1.0 - gWet);
    vec3 amb = (skyIrradiance(gLig) * INV_PI + vec3(0.003, 0.004, 0.007)) * GFOG_AMB;
    float phase = mix(atmHG(dot(rd, ld), GFOG_G), atmHG(dot(rd, ld), -0.15), 0.25);
    float k = (GFOG_DENSITY * hazeTime() + GFOG_RAIN * gWet) * open;
    float jit = volJitter(fragCoord, SubPixelOffset);

    float T = 1.0;
    vec3 L = vec3(0.0);
    for (int i = 0; i < GFOG_STEPS; i++) {
        float u = float(i) / float(GFOG_STEPS), v = float(i + 1) / float(GFOG_STEPS);
        float a = (t1 - t0) * u * (0.3 + 0.7 * u), b = (t1 - t0) * v * (0.3 + 0.7 * v);
        vec3 p = rd * (t0 + mix(a, b, jit));
        vec3 w = p - WorldOrigin.xyz;
        float h = gfProfile(w.y);
        float full = h > 0.0 ? gfDensity(w, h, noiseAmt * (1.0 - smoothstep(12.0, 32.0, b - a))) * k
            * mix(GFOG_NEAR_MIN, 1.0, smoothstep(4.0, GFOG_NEAR_DIST, length(p))) : 0.0;
        if (full * (b - a) < 0.001) continue;   // sela bening: bayangan tidak perlu dibaca
        float vis = volShadow(p);
        float s = full * mix(1.0, mix(GFOG_SHADE, 1.0, vis), smoothstep(0.02, 0.12, ld.y) * (1.0 - gWet));
        float od = full * GFOG_FALLOFF / max(ld.y, 0.12);
        vec3 S = sunC * GFOG_SUN * (vis * exp(-od) * phase + 0.3 * exp(-od * 0.25) / (4.0 * PI)) + amb;
        float st = exp(-s * (b - a));
        L += S * T * (1.0 - st);
        T *= st;
        if (T < 0.005) break;
    }
    // fix 258: warna kabut ditarik ke warna haze langit searah pandang, supaya menyatu (tidak putih pucat)
    vec3 fogLight = atmRainFog(L, gWet) * SKY_BRIGHT;
    if (T < 0.999) {
        vec3 hazeDir = normalize(vec3(rd.x, max(rd.y, 0.02), rd.z));
        fogLight = mix(fogLight, calcAerialColor(hazeDir) * (1.0 - T), GFOG_SKY_MATCH * open);
    }
    return color * T + fogLight;
}
#endif
#endif
