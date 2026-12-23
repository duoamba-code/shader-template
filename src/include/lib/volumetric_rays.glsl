#ifndef VOLUMETRIC_RAYS_INCLUDED
#define VOLUMETRIC_RAYS_INCLUDED

#include "common.glsl"
#include "shadow.glsl"
#include "atmosphere.glsl"
#include "clouds.glsl"

// Volumetric light shafts: a short ray march from the camera to every pixel through the AIR, asking
// the real cascaded shadow map at every step whether the sun reaches that point. Trees, roofs, cave
// mouths and window frames therefore cut true shafts out of the haze, in the sky and on terrain alike.
//
// Why here and not in PopulateVolume: the froxel compute passes of this template are empty stubs; the
// real dispatch layout (thread groups per ThreadLimit variant) is not in the template, and the volume is
// an rgba16f UAV, which ESSL 3.10 cannot read back, so no history could be kept in it anyway.
// This pass (the final surface radiance pass) already has the shadow cascades bound in the vanilla
// material and sees sky and terrain together.
//
// Temporal: every frame the samples are shifted by a different amount (blue-ish noise + the frame
// index taken from the TAA sub pixel offset). Few samples + noise looks grainy in one frame, and the
// engine's temporal AA accumulates the frames into smooth shafts. Set VOL_TEMPORAL 0 for a fixed
// pattern (no flicker, but visible noise without TAA).

#define VOL_ENABLED 1
#define VOL_ON_SKY 1             // 1 = berkas juga terlihat di langit (hanya mengurangi haze langit di tempat teduh, tidak menambah warna)
#define VOL_STEPS 6              // sampel dekat (berkas + visibilitas), 4 = ringan, 8 = halus
#define VOL_FAR_STEPS 3          // sampel jauh, hanya visibilitas matahari
#define VOL_SUNVIS_MIN_DIST 24.0 // benda lebih dekat dari ini: kabut jaraknya tidak terlihat
#define VOL_SKIP 0.004           // berkas di bawah porsi terang layar ini tidak dihitung
#define VOL_CLUMP 0.0            // gumpalan kabut pada berkas (0 = mati, 4 texelFetch per sampel terang)
#define VOL_CLUMP_SCALE 96.0     // ukuran pola (blok)
#define VOL_CLUMP_WIND vec2(0.6, 0.25)
#define VOL_MAX_DIST 48.0        // blocks: how far the haze is marched (sky pixels march this far)
#define VOL_DENSITY 0.012        // haze density per block
#define VOL_HEIGHT_FALLOFF 0.035 // haze thins out above the camera (1/block); 0 = uniform
// Mie lobes taken from phaseSunZenith. The defaults are as wide as the previous shafts (HG g = 0.6).
#define VOL_G 0.60               // main lobe: higher = narrower, only towards the sun
#define VOL_WIDE_WEIGHT 0.75     // weight of the main lobe
#define VOL_AMBIENT_G 0.05       // almost isotropic lobe
#define VOL_AMBIENT_WEIGHT 0.30  // higher = shafts visible further from the sun
#define VOL_CORE_G 0.9076          // tight lobe around the sun
#define VOL_NIGHT_STRENGTH 0.25  // moon shafts relative to the sun shafts
#define VOL_CORE_WEIGHT 0.015     // lobus Mie matahari (g sama dengan LUT), hanya di volumetric light
#define VOL_STRENGTH 0.11        // overall brightness of the shafts
#define VOL_TEMPORAL 1           // 1 = per frame jitter (needs TAA to be smooth)


// shafts appear gradually with the height of the body that casts them (SunDir.y)
#define VOL_SUN_FADE_START 0.02
#define VOL_SUN_FADE_END 0.28
#define VOL_MOON_FADE_START 0.30 // moon shafts only deep in the night, none are left at sunrise / sunset
#define VOL_MOON_FADE_END 0.60
#define VOL_CLOUD_VIEW_MIN 0.05  // share of the shafts that stays visible over an opaque cloud

// warna berkas = cahaya matahari setelah melewati atmosfer (transmitansi); bulan memakai warna cahayanya
vec3 volLightColor(vec3 light, vec3 viewDir, vec3 lightDir) {
    if (dot(lightDir, gLig) < 0.0) return light;
    return atmSunT(max(gCamAlt, 1.0) * 0.001, gLig.y) * SUN_INTENSITY;
}

// Matahari / bulan rendah: berkas TIDAK dimatikan, hanya opasitas dikurangi. Fade ke 0 cuma saat benar-benar terbenam.
#define VOL_LOW_OPACITY 0.7
float volCelestialFade(vec3 lightDir) {
    float y = dot(lightDir, gLig) > 0.0 ? gLig.y : -gLig.y;
    return mix(VOL_LOW_OPACITY, 1.0, smoothstep(0.0, 0.3, y)) * smoothstep(-0.03, 0.01, y);
}

// Henyey-Greenstein without the 1/4pi (VOL_STRENGTH absorbs it). c = dot(view ray, direction to the light).
float volPhase(float c, float g) {
    float d = 1.0 + g * g - 2.0 * g * c;
    return (1.0 - g * g) / (d * sqrt(d));
}

// One PCF lookup in one cascade (calcCascadeShadow without the normal bias and the second filter).
float volShadowCascade(int c, vec3 projPos) {
    float zbias = CascadesParameters[c].g * 2.0;
#if TRANSPILE_TARGET__GLSL
    vec2 uvShadow = projPos.xy * 0.5 + 0.5;
    float occluder = projPos.z * 0.5 + 0.5 - zbias;
#else
    vec2 uvShadow = vec2(projPos.x, -projPos.y) * 0.5 + 0.5;
    float occluder = projPos.z - zbias;
#endif
    float shadowScale = CascadesParameters[c].r;
    uvShadow *= shadowScale;
#if TRANSPILE_TARGET__GLSL
    uvShadow.y += 1.0 - shadowScale;
#endif
    vec4 samples = textureGather(s_ShadowCascades, vec3(uvShadow, float(c)), 0);
    vec2 weights = fract(uvShadow * ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.b + 0.5);
    return bilinearPCF(samples, weights, occluder);
}

// 1 = the light reaches this point (camera relative world position), 0 = shadowed.
float volShadow(vec3 worldPos) {
    float result = 1.0;
    int setBase = 0;
    int numSets = int(dot(clamp(CascadesPerSet, 0.0, 1.0), vec4(1.0)));
    for (int s = 0; s < numSets; s++) {
        int setEnd = min(setBase + int(CascadesPerSet[s]), 8);
        for (int c = setBase; c < setEnd; c++) {
            vec3 projPos = (CascadesShadowProj[c] * vec4(worldPos, 1.0)).xyz;
            if (all(lessThanEqual(abs(projPos), vec3(1.0)))) {
                result = min(result, volShadowCascade(c, projPos));
                break;
            }
        }
        setBase = setEnd;
    }
    return mix(1.0, result, shadowFarStrength(worldPos));    // far cascades lose the alpha cut-out, see shadow.glsl
}

float volJitter(vec2 fragCoord, vec4 subPixelOffset) {
    float frame = 0.0;
#if VOL_TEMPORAL
    frame = fract(subPixelOffset.x * 4096.0 + subPixelOffset.y * 2731.0) * 64.0;
#endif
    vec2 p2 = fragCoord + frame * 5.588238;
    return texelFetch(s_CausticsTexture, ivec3(ivec2(p2) & 511, BLUENOISE_LAYER), 0).r;
}

float volMiePhase(float c) {
    float wet = gWet * 0.5;
    float c2 = c * c;
    return VOL_WIDE_WEIGHT * atmPhaseMie(VOL_G - wet, c, c2)
        + VOL_AMBIENT_WEIGHT * atmPhaseMie(VOL_AMBIENT_G - wet, c, c2)
        + VOL_CORE_WEIGHT * atmPhaseMie(VOL_CORE_G - wet, c, c2);
}

float volClump(vec3 p) {
#if CLOUD_ENABLED
    if (VOL_CLUMP <= 0.0) return 1.0;
    vec2 w = p.xz - WorldOrigin.xz + VOL_CLUMP_WIND * clTime();
    float n = clSlice(0.0, fract(w / VOL_CLUMP_SCALE)).r;
    return max(1.0 + VOL_CLUMP * (n * 2.5 - 1.0), 0.0);
#else
    return 1.0;
#endif
}

// ---- Berkas cahaya = BAYANGAN di dalam haze yang sama dengan kabut ---------------------------------------------------------
// Kabut (atmosMarch) menganggap seluruh udara terang. Di tempat pohon / atap menutupi matahari, hamburan itu hilang.
// Berkas = -(hamburan haze yang hilang), jadi warnanya otomatis sama dengan gradasi kabut / langit (sunT, fase, ambient),
// bukan cahaya mentah yang ditambahkan. Tanpa bayangan hasilnya 0, kabut persis seperti tanpa pass ini.
float gVolDark = 0.0;   // integral (1 - cahaya) * kepekatan haze; satuan kedalaman optis (per blok x blok)

float volHazeDensity(vec3 p) {   // 1/blok di posisi p (relatif kamera); sama dengan dF di atmosMarch
    float h = max(gCamAlt + p.y * BLOCK_METERS, 0.0);
    return (FOG_EXT_BASE + FOG_EXT_RAIN * gWet) * BLOCK_METERS * exp(-h / FOG_HEIGHT);
}

// radiansi sumber (matahari = 10) setelah atmosfer; bulan memakai bobot dan warna yang sama dengan atmAerial
vec3 volHazeLight(vec3 ld) {
    float camKm = max(gCamAlt, 1.0) * 0.001;
    if (dot(ld, gLig) > 0.0) return 10.0 * atmSunT(camKm, gLig.y) * sunFade(gLig);
    return 10.0 * moonWeight(gLig) * ATM_MOON_TINT * atmSunT(camKm, -gLig.y);
}

float volHazePhase(vec3 viewDir, vec3 ld, float surfDist) {
    // batas yang sama dengan atmosMarch, supaya pengurangan bayangan tidak melebihi kabutnya
    return atmHG(atmGeoMu(dot(viewDir, ld), surfDist * BLOCK_METERS * 0.001), FOG_G) * (1.0 - 0.9 * gWet);   // sama dengan pF di atmosMarch
}

float volMarch(vec3 rayDir, float surfDist, vec3 lightDir, bool wantRays, bool wantVis,
    vec2 fragCoord, vec4 subPixelOffset) {
    gVolDark = 0.0;
    if (!wantRays) return 1.0;
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    float nearLen = min(surfDist, VOL_MAX_DIST * mix(1.35, 1.0, smoothstep(0.0, 0.3, lightDir.y)));
    if (nearLen < 0.5) return 1.0;
    float jitter = volJitter(fragCoord, subPixelOffset);
    int nSteps = min(VOL_STEPS, 3 + int(nearLen * 0.15));
    float dt = nearLen / float(nSteps);
    float transmittance = 1.0;
    for (int i = 0; i < VOL_STEPS; i++) {
        if (i >= nSteps) break;
        float t = (float(i) + jitter) * dt;
        vec3 p = rayDir * t;
        float dens = volHazeDensity(p);
        float known = 1.0 - smoothstep(shadowRange * 0.7, shadowRange, t);
        float lit = mix(1.0, volShadow(p), known);        // di luar jangkauan shadow map: dianggap terang
        gVolDark += (1.0 - lit) * dens * dt * transmittance;
        transmittance *= exp(-dens * dt);
    }
    return 1.0;
}

// Panggil sekali per piksel sebelum awan. surfDist: jarak benda (langit: 1e6).
float volPrepare(vec3 viewDir, float surfDist, bool hasGeo, vec3 baseLight, float sceneLum,
    bool raysAllowed, vec2 fragCoord, vec4 subPixelOffset) {
    gVolDark = 0.0;
    vec3 ld = DirectionalLightSourceWorldSpaceDirection.xyz;
    float len = length(ld);
    if (!isOverworld(FogSkyBlend.g) || len < 0.5) return 1.0;
    ld /= len;
    float up = volCelestialFade(ld);
    bool wantRays = false;
    if (raysAllowed && up > 0.0) {
        // batas atas sumbangan; kalau tidak akan terlihat, jangan baca shadow map
        float bound = luminance(volHazeLight(ld)) * volHazePhase(viewDir, ld, surfDist) * up
            * volHazeDensity(vec3(0.0)) * min(surfDist, VOL_MAX_DIST);
        wantRays = bound > VOL_SKIP * max(sceneLum, 0.02);
    }
    return volMarch(viewDir, surfDist, ld, wantRays, false, fragCoord, subPixelOffset);
}

// Berkas cahaya: berkas awan (positif) dikurangi haze yang teduh (negatif). Dipanggil setelah awan digambar.
vec3 volSceneRays(vec3 viewDir, float shaftDist, vec3 baseLight, float cloudVis,
    vec2 fragCoord, vec4 subPixelOffset) {
    vec3 ld = DirectionalLightSourceWorldSpaceDirection.xyz;
    float len = length(ld);
    if (!isOverworld(FogSkyBlend.g) || len < 0.5) return vec3(0.0);
    ld /= len;
    float up = volCelestialFade(ld);
    if (up <= 0.0 || cloudVis <= 0.0) return vec3(0.0);
    vec3 res = vec3(0.0);
#if CLOUD_ENABLED
    res = volLightColor(baseLight, viewDir, ld) * (up * (1.0 - gWet) * cloudVis)
        * cloudShafts(viewDir, ld, fragCoord, subPixelOffset.xy, shaftDist);
#endif
    if (gVolDark <= 0.0) return res;
    float cl = 1.0;
#if CLOUD_ENABLED
    cl = 1.0;   // sama dengan kabut: tanpa peredupan awan di kamera
#endif
    return res - volHazeLight(ld) * (gVolDark * volHazePhase(viewDir, ld, shaftDist) * up * cl * cloudVis);
}

#endif
