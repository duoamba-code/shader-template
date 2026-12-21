#ifndef VOLUMETRIC_RAYS_INCLUDED
#define VOLUMETRIC_RAYS_INCLUDED

#include "common.glsl"
#include "shadow.glsl"
#include "atmosphere.glsl"
#include "water_caustics.glsl"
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
#define VOL_STEPS 12             // shadow map lookups per pixel (8 = fast, 16 = clean)
#define VOL_MAX_DIST 48.0        // blocks: how far the haze is marched (sky pixels march this far)
#define VOL_DENSITY 0.012        // haze density per block
#define VOL_HEIGHT_FALLOFF 0.035 // haze thins out above the camera (1/block); 0 = uniform
// Mie lobes taken from phaseSunZenith. The defaults are as wide as the previous shafts (HG g = 0.6).
#define VOL_G 0.60               // main lobe: higher = narrower, only towards the sun
#define VOL_WIDE_WEIGHT 0.75     // weight of the main lobe
#define VOL_AMBIENT_G 0.05       // almost isotropic lobe
#define VOL_AMBIENT_WEIGHT 0.30  // higher = shafts visible further from the sun
#define VOL_CORE_G 0.93          // tight lobe around the sun
#define VOL_NIGHT_STRENGTH 0.25  // moon shafts relative to the sun shafts
#define VOL_CORE_WEIGHT 0.0      // 0.25 = as in phaseSunZenith (very bright, narrow centre)
#define VOL_STRENGTH 0.11        // overall brightness of the shafts
#define VOL_TEMPORAL 1           // 1 = per frame jitter (needs TAA to be smooth)

// ---- underwater rays: the same shadow map march, but through water ----
#define VOL_UW_ENABLED 1
#define VOL_UW_MAX_DIST 28.0     // blocks: how far the water is marched (sky / open water pixels march this far)
#define VOL_UW_DENSITY 0.045     // scattering per block (much denser than air)
#define VOL_UW_DEPTH_K 0.06      // light dies with depth: brighter towards the surface (1/block, camera relative)
#define VOL_UW_G 0.50            // (unused since fix 88, see the two lobes below)
// Fix 88: underwater Mie phase = two Henyey-Greenstein lobes, so the shafts read as GODRAYS: a wide lobe keeps them visible from the side, a tight
// forward lobe makes them blaze when you look towards the sun (peak ~80x the side value) and almost vanish when you look away.
#define VOL_UW_G_WIDE 0.55
#define VOL_UW_G_CORE 0.85
#define VOL_UW_CORE_WEIGHT 0.35  // share of the tight lobe
#define VOL_UW_PHASE_MAX 40.0    // cap of the phase (the very centre of the sun would burn a hole)
#define VOL_UW_STEPS 16          // shadow lookups per pixel under water (more steps = clean, sharp shafts; the air keeps VOL_STEPS)
#define VOL_UW_STRAND_CONTRAST 1.7  // contrast of the caustic strands inside the shafts (1 = the tiles as they are)
#define VOL_UW_STRENGTH 0.09     // overall brightness of the underwater shafts
#define VOL_UW_COLOR vec3(0.30, 0.78, 1.00)   // water absorbs red first: the shafts are blue-green
#define VOL_UW_IOR 1.333
#define VOL_UW_LOCAL_SHADOW 0    // 1 = also test the shadow at the point itself (kelp, boats under water): a second shadow lookup per step
#define VOL_UW_BEND 0.0          // 0 = shafts + phase use the REAL sun direction (one light centre), 1 = Snell bent direction (a second, more vertical centre appears)
#define VOL_UW_BEAMS 0.0         // radial beams around the apparent sun (0 = off). They depend only on the view angle, so they were glued
                                 // to the camera (the rays "followed the player"); the world anchored caustic strands replace them
#define VOL_UW_CORE 0.6          // soft bright centre where the beams meet (0 = off)
#define VOL_UW_PATTERN 0.55      // size of the caustic strands in the shafts (lower = wider beams)
#define VOL_UW_CAUSTIC 1         // 1 = the shafts follow the caustic pattern (the light is focused into bright strands)
#define VOL_UW_CAUSTIC_AMOUNT 1.0  // 0 = plain shafts, 1 = full caustic modulation
#define VOL_UW_CAUSTIC_BLUR 0.05 // blocks of blur per block of depth below the surface: deep water = softer strands

// sky tint of the air shafts by day, so they are not just the colour of the sun (grey against the blue sky)
#define VOL_SKY_TINT vec3(0.65, 1.00, 1.60)   // zenith blue, about neutral in brightness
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
    vec3 haze = mix(light, VOL_SKY_TINT * lum, VOL_SKY_MIX * day);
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
    return fract(52.9829189 * fract(dot(p2, vec2(0.06711056, 0.00583715))));
}

float volUwPhase(float c) {
    float p = (1.0 - VOL_UW_CORE_WEIGHT) * volPhase(c, VOL_UW_G_WIDE) + VOL_UW_CORE_WEIGHT * volPhase(c, VOL_UW_G_CORE);
    return min(p, VOL_UW_PHASE_MAX);
}

float volMiePhase(float c) {
    float wet = gWet * 0.5;
    float c2 = c * c;
    return VOL_WIDE_WEIGHT * atmPhaseMie(VOL_G - wet, c, c2)
        + VOL_AMBIENT_WEIGHT * atmPhaseMie(VOL_AMBIENT_G - wet, c, c2)
        + VOL_CORE_WEIGHT * atmPhaseMie(VOL_CORE_G - wet, c, c2);
}

// ONE march for air and water. Only the medium differs (uw): density, phase, light colour, and under water
// the bent light path + the caustic strands + the radial beams.
// rayDir   : normalised direction camera -> pixel (world axes)
// rayLen   : distance to the surface / to the end of the haze
// lightDir : normalised direction TOWARDS the light (the light the shadow map belongs to)
// lightCol : colour of that light (sun colour by day, orange at dusk, dim blue moon at night)
// amount   : 0..1 (sun height, rain)
vec3 calcVolRays(
    bool uw,
    vec3 rayDir,
    float rayLen,
    vec3 lightDir,
    vec3 lightCol,
    float amount,
    vec2 fragCoord,
    vec4 subPixelOffset,
    float time
) {
    rayLen = min(rayLen, uw ? VOL_UW_MAX_DIST : VOL_MAX_DIST);
    if (amount <= 0.0 || rayLen < 0.5) return vec3(0.0);

    // --- medium setup (once per pixel) ---
    vec3 travel = -lightDir;       // direction the light travels
    vec3 phaseDir = lightDir;
    float phase;
    vec3 originAbs = vec3(0.0);
    if (uw) {
        // the sun bends towards the vertical when it enters the water (Snell): phase, caustics and shadow lookups
        // all follow the bent ray, so shafts, caustics and the sun in the Snell window share ONE centre
        vec3 bent = refract(-lightDir, vec3(0.0, 1.0, 0.0), 1.0 / VOL_UW_IOR);
        travel = dot(bent, bent) > 0.5 ? normalize(mix(-lightDir, bent, VOL_UW_BEND)) : -lightDir;
        travel.y = min(travel.y, -0.15);
        phaseDir = -travel;
        phase = volUwPhase(dot(rayDir, phaseDir));
        originAbs = WAVE_WORLD_SIGN * WorldOrigin.xyz;       // camera in absolute blocks
    } else {
        phase = volMiePhase(dot(rayDir, lightDir));
    }

    float jitter = volJitter(fragCoord, subPixelOffset);
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    // short rays need fewer samples for the same spacing (2 .. 5 blocks per step)
    int nSteps = uw ? VOL_UW_STEPS : min(VOL_STEPS, 4 + int(rayLen * 0.2));
    float dt = rayLen / float(nSteps);
    float transmittance = 1.0;
    float lit = 0.0;
    for (int i = 0; i < VOL_UW_STEPS; i++) {   // VOL_UW_STEPS >= VOL_STEPS
        if (i >= nSteps) break;
        float t = (float(i) + jitter) * dt;
        vec3 p = rayDir * t;
        // beyond the shadow map nothing is known: fade the haze out instead of lighting it fully
        float known = 1.0 - smoothstep(shadowRange * 0.7, shadowRange, t);
        float dens;
        float w;
        if (uw) {
            dens = VOL_UW_DENSITY;
            // The shadow map compares the depth of p along the sun direction with everything between p and the sun, so
            // a lookup at p itself already includes what is above the water. No water level is needed.
            w = volShadow(p);
#if VOL_UW_CAUSTIC
            // caustic coordinate: the absolute xz of the point (no parallax, no water height): a vertical strand per caustic line, like real godrays
            vec2 cu = p.xz + originAbs.xz;
            w *= mix(1.0, waterCaustic(cu * VOL_UW_PATTERN, time, 0.0, VOL_UW_STRAND_CONTRAST), VOL_UW_CAUSTIC_AMOUNT);
#endif
        } else {
            dens = VOL_DENSITY * exp(-max(p.y, 0.0) * VOL_HEIGHT_FALLOFF);
            w = volShadow(p);
        }
        lit += w * known * dens * dt * transmittance;
        transmittance *= exp(-dens * dt);
    }

    if (!uw) {
        float night = mix(1.0, VOL_NIGHT_STRENGTH, nightFromSunHeight(gLig.y));
        return volLightColor(lightCol, rayDir, lightDir) * (lit * phase * VOL_STRENGTH * amount * night);
    }

    // radial beams: a 1D pattern of the angle around the apparent sun. Faded out at the very centre
    // (no pinwheel) and far from it.
    float cs = dot(rayDir, phaseDir);
    vec3 bx = normalize(cross(phaseDir, abs(phaseDir.z) < 0.9 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)));
    vec3 by = cross(phaseDir, bx);
    float ang = atan(dot(rayDir, by), dot(rayDir, bx) + 1e-6) * 0.15915494;   // one turn = 1
    int tile = textureSize(s_CausticsTexture, 0).x;
    float n1 = atlasBilinear(vec2(ang * 2.0, 0.21 + time * 0.012), CAUSTIC_LAYER_A, ivec2(0), tile).r;
    float n2 = atlasBilinear(vec2(ang * 3.0, 0.67 - time * 0.017), CAUSTIC_LAYER_B, ivec2(0), tile).r;
    float beam = smoothstep(0.12, 0.65, 0.5 * (n1 + n2));
    float beamAmt = VOL_UW_BEAMS * smoothstep(0.02, 0.16, 1.0 - cs) * smoothstep(-0.1, 0.7, cs);
    float shaft = phase * mix(1.0, 0.35 + 1.5 * beam, beamAmt);
    float core = VOL_UW_CORE * pow(max(cs, 0.0), 40.0);
    return lightCol * VOL_UW_COLOR * (lit * (shaft + core * 4.0) * VOL_UW_STRENGTH * amount);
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
    bool uw = isUnderwaterFog();
    vec3 res = vec3(0.0);
#if CLOUD_ENABLED
    if (!uw) {
        res = volLightColor(baseLight, viewDir, ld) * (up * (1.0 - gWet) * cloudVis)
            * cloudShafts(viewDir, ld, fragCoord, subPixelOffset.xy, shaftDist);
    }
    // clouds block the shafts. Sampled at the camera only: one value for the whole screen,
    // so the cloud pattern cannot draw arcs / steps into the haze
    baseLight *= cloudSunTransmittance(vec3(0.0), ld);
#endif
    float amount = uw ? up : up * (1.0 - 0.7 * gWet) * cloudVis;
    return res + calcVolRays(uw, viewDir, rayLen, ld, baseLight, amount, fragCoord, subPixelOffset, waterTime());
}

#endif
