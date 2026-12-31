#ifndef WATER_INCLUDED
#define WATER_INCLUDED

// Air: SATU medium untuk semua pass (dari luar dan dari dalam air).
//   warna = warna * T + FOG * (1 - T),  T = exp(-WATER_EXT * jarak di dalam air)
//   jarak tak hingga (tidak ada geometri) = FOG murni, jadi terrain jauh dan "langit" air menyatu.
// Perlu uniform SunDir, SunColor.

#include "common.glsl"
#include "atmosphere.glsl"
#include "lighting.glsl"

// Koefisien dari sky_water.glsl (1/m; 650, 550, 450 nm)
// fix 163: saat hujan air keruh (aliran air hujan, partikel naik): WATER_TURB dikali (1 + WATER_RAIN_TURBID x hujan)
#define WATER_TURB (WATER_TURBIDITY * (1.0 + WATER_RAIN_TURBID * gWet))
#define WATER_A (vec3(0.340, 0.0565, 0.0092) + vec3(0.0002 * WATER_TURB))   // serapan
#define WATER_B vec3(0.0008, 0.0019, 0.0045)               // hamburan molekul
#define WATER_BP (0.002 * WATER_TURB)                      // hamburan partikel
#define WATER_EXT (WATER_A + WATER_B + vec3(WATER_BP))     // ekstingsi
#define WATER_KD (WATER_A + 0.5 * WATER_B + vec3(0.018 * WATER_BP))              // atenuasi difus
#define WATER_MIE_MU_MAX 0.55     // fix 270: puncak lobus maju diturunkan (0.88 = cakram terang bulat di sekitar matahari). Jauh dari matahari tidak berubah
#define WATER_MIE_SOFT 0.30       // lebar peralihan halus di batas itu
float waterMieMu(float mu) {
    float h = max(WATER_MIE_SOFT - abs(mu - WATER_MIE_MU_MAX), 0.0) / WATER_MIE_SOFT;
    return min(mu, WATER_MIE_MU_MAX) - h * h * WATER_MIE_SOFT * 0.25;
}
#define WATER_FOG_MIE 1           // 1 = lobus partikel (g 0.9) di fog air; 0 = isotropik (Mie di volumetric light saja)
#define WATER_IOR 1.333
#define WATER_WINDOW_FLAT 0.65    // fix 102: how much the wave normal is flattened for the window test (0 = raw wave normal, 1 = flat surface). Raw waves cut the edge into jagged blobs
#define WATER_WINDOW_HAZE 0.40    // fix 102: sky seen through the window is hazed by the water between the camera and the surface (0 = off); blends window and water colour
// Fix 97: under water the surface colour (water fog where SSR misses, SSR where it hits) is composed in ONE place, DeferredIndirectSpecular,
// so the water pass can no longer cover the reflection with fog. 0 = fix 93 behaviour (both passes).
#define UW_MIRROR_IN_SPECULAR 1
#define UW_ALPHA_CAP 1.0          // fix 101: solid outside the Snell window

#ifdef WATER_EYE_UNIFORM
uniform vec4 CameraLightIntensity;
#endif

float waterEye() {
#ifdef WATER_EYE_UNIFORM
    return clamp(CameraLightIntensity.y, 0.05, 1.0);
#else
    return 1.0;
#endif
}

// Fog air = hamburan tunggal baked (sky_water.glsl). dir = arah sinar (kamera -> piksel).
#define UW_EYE_DEPTH 10.0         // perkiraan kedalaman kamera (m) saat cahaya di mata habis
#define UW_UP_DEPTH 4.0           // kedalaman minimum untuk sinar ke atas (batas jarak ke permukaan)
#define WATER_SURFACE_DEPTH 0.5   // kedalaman awal (m) saat melihat air dari luar: cahaya matahari belum banyak terserap
// fix 274: status menyelam harus sama dengan isUnderwaterFog() (uniform engine ATAU fog start ~0). Versi 267-273
// hanya membaca CameraIsUnderwater; kalau engine tidak mengisinya, latar dan benda memakai rumus kabut berbeda.
#ifdef UW_CAMERA_UNIFORM
bool waterCamUnder() { return CameraIsUnderwater.r > 0.0 || FogAndDistanceControl.r < 0.05; }   // 0.05 = UW_DETECT_START_MAX
#endif
float waterMinDepth() {
#ifdef UW_CAMERA_UNIFORM
    return waterCamUnder() ? UW_UP_DEPTH : WATER_SURFACE_DEPTH;
#else
    return UW_UP_DEPTH;
#endif
}

vec3 waterExpInt(vec3 k, float d) {
    vec3 x = k * d;
    vec3 small = step(abs(x), vec3(1e-3));
    return mix(d * (1.0 - exp(-x)) / (x + small), d * (1.0 - 0.5 * x), small);
}
// fix 163: hujan = tanpa matahari dan air keruh: warna hamburan air memudar ke abu-abu dan sedikit meredup (fog air, bawah dan atas permukaan)
vec3 waterRainTone(vec3 c) {
    return mix(c, vec3(luminance(c)), WATER_RAIN_DESAT * gWet) * mix(1.0, WATER_RAIN_DIM, gWet);
}
// Warna fog air dihitung dari cahaya langit (matahari + kubah langit, malam: bulan) yang disaring air. Hanya warnanya: luminansi tetap.
vec3 waterSkyColor(vec3 c, vec3 sd) {
#ifdef UW_CAMERA_UNIFORM
    if (waterCamUnder()) return c;   // fix 271: saat menyelam warnanya biru fisik seperti fix 185
#endif
    vec3 light = 10.0 * skySunTrans(sd) * max(sd.y, 0.0)
        + 0.93 * (skyIrradiance(sd) + moonWeight(sd) * skyIrradiance(-sd));
    vec3 tinted = light * exp(-WATER_A * UW_TINT_DEPTH);
    float lt = luminance(tinted);
    if (!(lt > 1e-6)) return c;
    return mix(c, tinted * (luminance(c) / lt), UW_SKY_COLOR);
}
// hamburan tunggal sepanjang sinar; z0 = kedalaman titik awal (positif ke bawah)
// fix 233: bagian jalur pandang yang kena matahari (dari bayangan froxel). 1 = tidak ada data / terbuka.
float gWaterSunVis = 1.0;

vec3 waterInscatter(vec3 rd, float d, float z0, vec3 sd, bool toSurface) {
    z0 = max(z0, waterMinDepth());   // sama untuk semua arah, supaya tidak ada garis di horizon
    // fix 214: dulu SEMUA sinar dipotong di bidang z0 blok di atas kamera, jadi benda punya garis batas yang ikut player.
    // Hanya latar / permukaan yang dipotong; untuk benda jaraknya asli, cuma kemiringan naiknya dibatasi (halus).
    float ry = rd.y;
    // fix 272: saat menyelam, benda dan latar memakai rumus yang SAMA (seperti fix 185) supaya benda jauh menyatu dengan latar.
    // Batas permukaan dibuat halus (soft-min) supaya tidak ada garis.
    bool uwRay = true;
#ifdef UW_CAMERA_UNIFORM
    uwRay = waterCamUnder();
#endif
    if (uwRay) {
        float q = d * max(rd.y, 0.0) / z0;
        d /= sqrt(sqrt(1.0 + q * q * q * q));
    } else if (toSurface) d = min(d, z0 / max(rd.y, 1e-4));   // ke atas sinar berhenti di permukaan
    else if (ry > 0.0) ry /= 1.0 + ry * d / z0;
    vec2 hz = sd.xz / WATER_IOR;
    vec3 sw = vec3(hz.x, sqrt(1.0 - dot(hz, hz)), hz.y);   // matahari di dalam air
    float ci = max(sd.y, 0.0);
    float st = sqrt(1.0 - ci * ci) / WATER_IOR, ct = sqrt(1.0 - st * st);
    float rs = (ci - WATER_IOR * ct) / (ci + WATER_IOR * ct), rp = (ct - WATER_IOR * ci) / (ct + WATER_IOR * ci);
    vec3 Es = 10.0 * skySunTrans(sd) * ((1.0 - 0.5 * (rs * rs + rp * rp)) * ci / sw.y) * rainSunTrans(gWet);
    // langit (termasuk zenith) dari tabel atmosfer; malam: cahaya bulan dengan bobot yang sama seperti langit
    vec3 Ea = 0.93 * (skyIrradiance(sd) + moonWeight(sd) * skyIrradiance(-sd)) * rainAmbientKeep(gWet);
    float mu = dot(rd, sw);
    float pm = 0.06225 * (1.0 + 0.835 * mu * mu);
#if WATER_FOG_MIE
    float pp = (1.0 - 0.81) / (4.0 * PI * pow(1.81 - 1.8 * waterMieMu(mu), 1.5));
#else
    float pp = 1.0 / (4.0 * PI);
#endif
    vec3 Ss = (WATER_B * pm + vec3(WATER_BP * pp)) * Es * exp(-WATER_KD * z0 / sw.y) * gWaterSunVis;
    vec3 Sa = (WATER_B + vec3(WATER_BP)) / (2.0 * PI) * Ea * exp(-WATER_KD * z0 / 0.83);
    return waterRainTone(waterSkyColor(Ss * waterExpInt(WATER_EXT - WATER_KD * ry / sw.y, d)
        + Sa * waterExpInt(WATER_EXT - WATER_KD * ry / 0.83, d), sd));
}
// koefisien sumber hamburan matahari di air (radiansi per meter pada kedalaman 0): S(z) = coef * exp(-KD * z / swY).
// Sama dengan Ss di waterInscatter; dipakai juga berkas cahaya bawah air supaya warnanya identik dengan fog air.
vec3 waterSunSource(vec3 rd, vec3 sd, out float swY) {
    vec2 hz = sd.xz / WATER_IOR;
    vec3 sw = vec3(hz.x, sqrt(1.0 - dot(hz, hz)), hz.y);
    float ci = max(sd.y, 0.0);
    float st = sqrt(1.0 - ci * ci) / WATER_IOR, ct = sqrt(1.0 - st * st);
    float rs = (ci - WATER_IOR * ct) / (ci + WATER_IOR * ct), rp = (ct - WATER_IOR * ci) / (ct + WATER_IOR * ci);
    vec3 Es = 10.0 * skySunTrans(sd) * ((1.0 - 0.5 * (rs * rs + rp * rp)) * ci / sw.y) * rainSunTrans(gWet);
    float mu = dot(rd, sw);
    float pm = 0.06225 * (1.0 + 0.835 * mu * mu);
#if WATER_FOG_MIE
    float pp = (1.0 - 0.81) / (4.0 * PI * pow(1.81 - 1.8 * waterMieMu(mu), 1.5));
#else
    float pp = 1.0 / (4.0 * PI);
#endif
    swY = sw.y;
    return waterSkyColor((WATER_B * pm + vec3(WATER_BP * pp)) * Es, sd);
}
float waterEyeDepth() { return (1.0 - waterEye()) * UW_EYE_DEPTH; }

vec3 waterFogColor(vec3 dir) {
    return waterInscatter(dir, 200.0, waterEyeDepth(), gLig, true) * UW_BRIGHT;
}
// tanpa arah (mendatar)
vec3 waterFogColor() { return waterFogColor(vec3(0.0, 0.0, 1.0)); }

vec3 waterTransmittance(float d) {
    return exp(-WATER_EXT * max(d, 0.0));
}

#define WATER_VIS_SCALE 1.0       // < 1 = bisa melihat lebih jauh
vec3 waterFog(vec3 color, float d, vec3 dir) {
    float dd = max(d, 0.0) * WATER_VIS_SCALE;
    vec3 S = waterInscatter(dir, min(dd, 200.0), waterEyeDepth(), gLig, false);
    return color * exp(-WATER_EXT * dd) + S * UW_BRIGHT;
}
vec3 waterFog(vec3 color, float d) { return waterFog(color, d, vec3(0.0, 0.0, 1.0)); }

// Opacity of the water surface seen from below. 0 = window (air / sky seen through), 1 = mirror of the water body.
// fix 102: smooth. (1) the wave normal is partly flattened, so the rim follows the big shape of the surface and not every ripple;
// (2) the rim is wide (WATER_WINDOW_EDGE); (3) the real dielectric Fresnel (water -> air, unpolarised) is the floor, so the surface
// already reflects a little inside the window and climbs smoothly to 1 at the critical angle.
// fix 107: alpha of the water surface seen from below = the OLD shader's (fix 83): the exact unpolarised Fresnel of water -> air (1.0 beyond the critical angle, total internal
// reflection), plus the soft edge of the Snell cone (sin^2 of the refracted angle from WATER_RIM_START to 1). The surface is then blended as
//   result = dst * (1 - F) + mirror * F
// (DeferredWater makes dst * (1 - F), DeferredIndirectSpecular adds mirror * F). The wave normal is partly flattened (WATER_WINDOW_FLAT) so the rim is not cut into blobs.
#define UW_SURF_DEBUG 0            // fix 109: water surface seen from below: 1 = alpha a (Fresnel + rim) as grey, 2 = SSR confidence as grey, 3 = SSR weight used as grey, 4 = mirror colour at alpha 1, 5 = raw SSR colour where there is a hit (nothing else drawn there)
#define UW_RIPPLE 0.0              // ripple contrast of the mirror seen from below (0 = off)
#define WATER_RIM_START 0.78       // old SNELL_EDGE_START
float waterFresnelFromBelow(float nDotV, float ior) {
    float sin2t = ior * ior * (1.0 - nDotV * nDotV);
    if (sin2t >= 1.0) return 1.0;
    float cosT = sqrt(1.0 - sin2t);
    float rs = (ior * nDotV - cosT) / (ior * nDotV + cosT);
    float rp = (ior * cosT - nDotV) / (ior * cosT + nDotV);
    return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}
// normal facing the camera, partly flattened
vec3 waterUwNormal(vec3 n, vec3 dir) {
    if (dot(n, dir) > 0.0) n = -n;
    vec3 flatN = vec3(0.0, n.y < 0.0 ? -1.0 : 1.0, 0.0);
    n = normalize(mix(n, flatN, WATER_WINDOW_FLAT));
    if (dot(n, dir) > 0.0) n = -n;
    return n;
}
float waterSnellRim(vec3 n, vec3 dir) {
    float cosi = clamp(-dot(waterUwNormal(n, dir), dir), 0.0, 1.0);
    return smoothstep(WATER_RIM_START, 1.0, WATER_IOR * WATER_IOR * (1.0 - cosi * cosi));
}
// every pixel the water pass touches under water, but not the water surface itself
float waterWindowAlpha(vec3 n, vec3 dir) {
    return waterSnellRim(n, dir);
}
// the water SURFACE pixel seen from below
float waterSurfaceAlpha(vec3 n, vec3 dir, float dist) {
    float cosi = clamp(-dot(waterUwNormal(n, dir), dir), 0.0, 1.0);
    return max(waterFresnelFromBelow(cosi, WATER_IOR), waterSnellRim(n, dir));
}

// fix 104: Fresnel of the water surface seen from above + sky visibility. SHARED by DeferredWater (alpha) and DeferredIndirectSpecular (the reflection that is
// added after the SSR pass), so the two passes agree: the water pass makes the body transparent by (1 - F), the specular pass adds F * reflection.
#define WATER_FAR_MIRROR 0.70      // tambahan pantulan di kejauhan (0 = hanya Fresnel sudut)
#define WATER_FAR_START 24.0       // blok
#define WATER_FAR_END 160.0
float gWaterDist = 0.0;            // jarak ke permukaan (blok), diisi pass air dan indirect sebelum dipanggil

float waterReflFresnel(vec3 n, vec3 dir) {
    // hanya sudut pandang (dipakai sama oleh pass air dan indirect): kaki pemain = lihat ke bawah = pudar, makin jauh = makin penuh
    // fix 163: saat hujan permukaan air memantulkan langit kelabu lebih kuat: F0 naik, makin cepat jadi cermin penuh
    float nDotV = clamp01(dot(n, -dir));
    float f0 = mix(WATER_SURF_F0, WATER_RAIN_F0, gWet);
    float full = mix(WATER_FRESNEL_FULL, WATER_RAIN_FRESNEL_FULL, gWet);
    float pw = mix(WATER_FRESNEL_POW, WATER_RAIN_FRESNEL_POW, gWet);
    float x = pow(clamp01((1.0 - nDotV) * full), pw);
    float F = clamp01((f0 + (1.0 - f0) * x) * WATER_REFL_STRENGTH);
    return mix(F, 1.0, WATER_FAR_MIRROR * smoothstep(WATER_FAR_START, WATER_FAR_END, gWaterDist));
}
// fix 106: no dependence on the ray elevation any more (R.y near 0 = far water near the horizon, side of a water column: that gave a reflection of ZERO
// while the Fresnel was already ~1 = opaque black). Below the horizon the sky is clamped to the horizon colour (analyticReflSky); only the sky light
// of the pixel decides, and never to zero (WATER_REFL_VIS_MIN: covered water still reflects a little).
#define WATER_REFL_VIS_MIN 0.20
float waterReflVis(vec3 R, float skyLm) {
    return mix(WATER_REFL_VIS_MIN, 1.0, smoothstep(0.5, 1.0, skyLm));
}

// fix 102: haze of the water between the camera and the surface, for the sky seen through the window. 0 = clear, up to WATER_WINDOW_HAZE.
float waterWindowHaze(float dist) {
    return WATER_WINDOW_HAZE * (1.0 - luminance(waterTransmittance(dist)));
}

// WaterDepth = depth permukaan air; valid kalau ada di depan geometri di belakangnya.
bool waterDepthValid(float wd, float sceneDepth) {
    return wd > 0.01 && wd < 0.9999 && wd <= sceneDepth + 3e-5;
}

#endif
