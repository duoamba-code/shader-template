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
#define VOL_ON_SKY 1             // 0 = langit murni seperti HTML, 1 = volumetric light juga ditambahkan ke langit
#define VOL_STEPS 6              // sampel dekat (berkas + visibilitas), 4 = ringan, 8 = halus
#define VOL_FAR_STEPS 3          // sampel jauh, hanya visibilitas matahari
#define VOL_SUNVIS_MIN_DIST 24.0 // benda lebih dekat dari ini: kabut jaraknya tidak terlihat
#define VOL_SKIP 0.004           // berkas di bawah porsi terang layar ini tidak dihitung
#define VOL_CLUMP 0.5            // gumpalan kabut pada berkas (0 = mati, 4 texelFetch per sampel terang)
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

float volCelestialFade(vec3 lightDir) {
    return dot(lightDir, gLig) > 0.0
        ? smoothstep(VOL_SUN_FADE_START, VOL_SUN_FADE_END, gLig.y)
        : smoothstep(VOL_MOON_FADE_START, VOL_MOON_FADE_END, -gLig.y);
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

float gVolLit = 0.0;   // integral udara terang dari march terakhir

// Satu march untuk dua kebutuhan: integral berkas (gVolLit) dan porsi sinar yang kena matahari (hasil).
// surfDist = jarak benda (langit: 1e6).
float volMarch(vec3 rayDir, float surfDist, vec3 lightDir, bool wantRays, bool wantVis,
    vec2 fragCoord, vec4 subPixelOffset) {
    gVolLit = 0.0;
    if (!wantRays && !wantVis) return 1.0;
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    float nearLen = min(surfDist, VOL_MAX_DIST);
    float farLen = wantVis ? min(surfDist, shadowRange * 0.9) : nearLen;
    if (nearLen < 0.5) return 1.0;
    float jitter = volJitter(fragCoord, subPixelOffset);

    int nSteps = min(VOL_STEPS, 3 + int(nearLen * 0.15));
    float dt = nearLen / float(nSteps);
    float transmittance = 1.0, visNear = 0.0;
    for (int i = 0; i < VOL_STEPS; i++) {
        if (i >= nSteps) break;
        float t = (float(i) + jitter) * dt;
        vec3 p = rayDir * t;
        float sh = volShadow(p);
        visNear += sh;
        if (wantRays) {
            float known = 1.0 - smoothstep(shadowRange * 0.7, shadowRange, t);
            float dens = VOL_DENSITY * exp(-max(p.y, 0.0) * VOL_HEIGHT_FALLOFF);
            float clump = sh > 0.0 ? volClump(p) : 1.0;   // sampel dalam bayangan: noise tidak perlu
            gVolLit += sh * known * dens * clump * dt * transmittance;
            transmittance *= exp(-dens * dt);
        }
    }
    if (!wantVis) return 1.0;
    visNear /= float(nSteps);

    float rest = farLen - nearLen, visFar = 0.0;
    if (rest > 1.0) {
        for (int i = 0; i < VOL_FAR_STEPS; i++) {
            visFar += volShadow(rayDir * (nearLen + rest * (float(i) + jitter) / float(VOL_FAR_STEPS)));
        }
        visFar /= float(VOL_FAR_STEPS);
    } else {
        rest = 0.0;
    }
    float vis = (visNear * nearLen + visFar * rest) / (nearLen + rest);
    // bagian di luar jangkauan shadow map dianggap terang
    return mix(1.0, vis, clamp01(farLen / max(surfDist, 1e-3)));
}

// Panggil sekali per piksel sebelum kabut jarak dan awan. surfDist: jarak benda (langit: 1e6).
// Hasil: visibilitas matahari untuk gSunVis. Berkasnya disimpan untuk volSceneRays().
float volPrepare(vec3 viewDir, float surfDist, bool hasGeo, vec3 baseLight, float sceneLum,
    bool raysAllowed, vec2 fragCoord, vec4 subPixelOffset) {
    gVolLit = 0.0;
    vec3 ld = DirectionalLightSourceWorldSpaceDirection.xyz;
    float len = length(ld);
    if (!isOverworld(FogSkyBlend.g) || len < 0.5) return 1.0;
    ld /= len;
    float up = smoothstep(0.0, 0.07, ld.y) * volCelestialFade(ld);
    bool wantVis = hasGeo && gLig.y > 0.0 && surfDist > VOL_SUNVIS_MIN_DIST && dot(ld, gLig) > 0.0;
    bool wantRays = false;
    if (raysAllowed && up > 0.0) {
        // batas atas sumbangan berkas; kalau tidak akan terlihat, jangan baca shadow map untuknya
        float night = mix(1.0, VOL_NIGHT_STRENGTH, nightFromSunHeight(gLig.y));
        float bound = luminance(volLightColor(baseLight, viewDir, ld)) * volMiePhase(dot(viewDir, ld))
            * VOL_STRENGTH * up * (1.0 - 0.7 * gWet) * night * VOL_DENSITY * min(surfDist, VOL_MAX_DIST);
        wantRays = bound > VOL_SKIP * max(sceneLum, 0.02);
    }
    return volMarch(viewDir, surfDist, ld, wantRays, wantVis, fragCoord, subPixelOffset);
}

// Berkas cahaya (awan + udara), dipanggil setelah awan digambar.
vec3 volSceneRays(vec3 viewDir, float shaftDist, vec3 baseLight, float cloudVis,
    vec2 fragCoord, vec4 subPixelOffset) {
    vec3 ld = DirectionalLightSourceWorldSpaceDirection.xyz;
    float len = length(ld);
    if (!isOverworld(FogSkyBlend.g) || len < 0.5) return vec3(0.0);
    ld /= len;
    float up = smoothstep(0.0, 0.07, ld.y) * volCelestialFade(ld);
    if (up <= 0.0 || cloudVis <= 0.0) return vec3(0.0);
    vec3 res = vec3(0.0);
#if CLOUD_ENABLED
    res = volLightColor(baseLight, viewDir, ld) * (up * (1.0 - gWet) * cloudVis)
        * cloudShafts(viewDir, ld, fragCoord, subPixelOffset.xy, shaftDist);
#endif
    if (gVolLit <= 0.0) return res;
#if CLOUD_ENABLED
    baseLight *= cloudSunTransmittance(vec3(0.0), ld);
#endif
    float amount = up * (1.0 - 0.7 * gWet) * cloudVis;
    float night = mix(1.0, VOL_NIGHT_STRENGTH, nightFromSunHeight(gLig.y));
    return res + volLightColor(baseLight, viewDir, ld)
        * (gVolLit * volMiePhase(dot(viewDir, ld)) * VOL_STRENGTH * amount * night);
}

#endif
