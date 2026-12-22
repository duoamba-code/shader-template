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
#define VOL_ON_SKY 0             // 0 = langit murni seperti HTML, 1 = volumetric light juga ditambahkan ke langit
#define VOL_STEPS 12             // shadow map lookups per pixel (8 = fast, 16 = clean)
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

// sky tint of the air shafts by day = hue of the baked sky irradiance
#define VOL_SKY_MIX 0.65                      // 0 = sun colour only, 1 = zenith colour only

#define VOL_SUN_WHITE 0.75       // shafts around the sun: 0 = sun colour, 1 = white
#define VOL_SUN_CONE_LOW 0.55    // cos(angle to the light) where the white starts ...
#define VOL_SUN_CONE_HIGH 0.95   // ... and where it is complete. Outside: the haze colour (sky tint)
// shafts appear gradually with the height of the body that casts them (SunDir.y)
#define VOL_SUN_FADE_START 0.02
#define VOL_SUN_FADE_END 0.28
#define VOL_MOON_FADE_START 0.30 // moon shafts only deep in the night, none are left at sunrise / sunset
#define VOL_MOON_FADE_END 0.60
#define VOL_CLOUD_VIEW_MIN 0.05  // share of the shafts that stays visible over an opaque cloud

vec3 volLightColor(vec3 light, vec3 viewDir, vec3 lightDir) {
    float day = smoothstep(0.02, 0.5, gLig.y);
    float lum = luminance(light);
    vec3 irr = skyIrradiance(gLig);
    vec3 haze = mix(light, irr * (lum / max(luminance(irr), 1e-4)), VOL_SKY_MIX * day);
    vec3 nearSun = mix(light, vec3(lum), VOL_SUN_WHITE * smoothstep(0.02, 0.25, gLig.y));
    float w = smoothstep(VOL_SUN_CONE_LOW, VOL_SUN_CONE_HIGH, dot(viewDir, lightDir))
        * step(0.0, dot(lightDir, gLig));   // the moon keeps its colour
    return mix(haze, nearSun, w);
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

// shafts di udara saja; di air: lib/water_light.glsl
vec3 calcVolRays(vec3 rayDir, float rayLen, vec3 lightDir, vec3 lightCol, float amount,
    vec2 fragCoord, vec4 subPixelOffset) {
    rayLen = min(rayLen, VOL_MAX_DIST);
    if (amount <= 0.0 || rayLen < 0.5) return vec3(0.0);
    float phase = volMiePhase(dot(rayDir, lightDir));
    float jitter = volJitter(fragCoord, subPixelOffset);
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    int nSteps = min(VOL_STEPS, 4 + int(rayLen * 0.2));
    float dt = rayLen / float(nSteps);
    float transmittance = 1.0;
    float lit = 0.0;
    for (int i = 0; i < VOL_STEPS; i++) {
        if (i >= nSteps) break;
        float t = (float(i) + jitter) * dt;
        vec3 p = rayDir * t;
        float known = 1.0 - smoothstep(shadowRange * 0.7, shadowRange, t);
        float dens = VOL_DENSITY * exp(-max(p.y, 0.0) * VOL_HEIGHT_FALLOFF);
        lit += volShadow(p) * known * dens * dt * transmittance;
        transmittance *= exp(-dens * dt);
    }
    float night = mix(1.0, VOL_NIGHT_STRENGTH, nightFromSunHeight(gLig.y));
    return volLightColor(lightCol, rayDir, lightDir) * (lit * phase * VOL_STRENGTH * amount * night);
}

// Everything a pass needs for its shafts, in one call (the final pass and the water pass used to repeat this):
// celestial fade, cloud beams, clouds blocking the light, then the march.
// rayLen    : distance to the surface (sky: the haze range)    shaftDist : same, for the cloud beams (sky: 1e6)
// baseLight : colour of the light (sun / moon)                 cloudVis  : share of the shafts visible behind the clouds
vec3 volSceneRays(vec3 viewDir, float rayLen, float shaftDist, vec3 baseLight, float cloudVis,
    vec2 fragCoord, vec4 subPixelOffset) {
    vec3 ld = DirectionalLightSourceWorldSpaceDirection.xyz;
    float len = length(ld);
    if (!isOverworld(FogSkyBlend.g) || len < 0.5) return vec3(0.0);
    ld /= len;
    float up = smoothstep(0.0, 0.07, ld.y) * volCelestialFade(ld);
    if (up <= 0.0) return vec3(0.0);
    vec3 res = vec3(0.0);
#if CLOUD_ENABLED
    res = volLightColor(baseLight, viewDir, ld) * (up * (1.0 - gWet) * cloudVis)
        * cloudShafts(viewDir, ld, fragCoord, subPixelOffset.xy, shaftDist);
    baseLight *= cloudSunTransmittance(vec3(0.0), ld);
#endif
    float amount = up * (1.0 - 0.7 * gWet) * cloudVis;
    return res + calcVolRays(viewDir, rayLen, ld, baseLight, amount, fragCoord, subPixelOffset);
}

#endif
