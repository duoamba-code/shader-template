#ifndef FOG_INCLUDED
#define FOG_INCLUDED

#include "common.glsl"
#include "atmosphere.glsl"
#include "water_medium.glsl"

// Aerial perspective fog.
//
// Needs these uniforms declared by the including shader:
//   SunDir, SunColor, FogColor, FogAndDistanceControl, RenderChunkFogAlpha
//
// Distant geometry is blended towards the colour of the atmosphere in the direction it is seen
// in, so terrain melts into the sky instead of into one flat fog colour.

// Extinction per block.
#define AERIAL_FOG_DENSITY 0.004
#define AERIAL_FOG_DENSITY_RAIN 0.0065
#define SUN_DISC_BRIGHT 30.0
#define MOON_DISC_BRIGHT 2.0
#define AERIAL_DEPTH 0.6             // air depth given to phaseSunZenith: higher = stronger / bluer haze
#define AERIAL_FOG_START 24.0        // blocks without haze in clear weather

// Camera under water = the engine's water fog: fog start 0. The threshold used to be 1e-4 (exact zero only); if a game
// version / biome leaves a small non zero start the whole under water look (fog, window, caustics, shafts) switches off.
// UW_DETECT_START_MAX: fog start (blocks) below which the camera counts as under water. Normal air fog starts much further out.
// UW_DETECT_END_MAX: optional, > 0 also accepts a fog END below it while the start is below UW_DETECT_END_START (0 = off).
#define UW_DETECT_START_MAX 0.05
#define UW_DETECT_END_ENABLED 0   // 1 = also use the fog end (UW_DETECT_END_MAX)
#define UW_DETECT_END_MAX 0.0
#define UW_DETECT_END_START 8.0
// CAMERA_IS_UNDERWATER_UNIFORM: defined by the passes that declare `uniform vec4 CameraIsUnderwater;` (the engine's own flag, the one the
// vanilla water passes use). It is checked FIRST; the fog test below stays as a second signal (a pass / version where the flag is not
// filled in still works through it). UW_DETECT_FLAG_ONLY 1 = trust the flag alone (when it is available).
#define UW_DETECT_FLAG_ONLY 0
// 1 = treat the camera as always under water (test: shows whether the under water look itself renders; detection is then not the problem)
#define UW_FORCE 0
bool isUnderwaterFog() {
#if UW_FORCE
    return true;      // test switch: every under water branch on, whatever the engine says
#endif
#ifdef CAUSTICS_PARAMS_UNIFORM
    // vanilla's own flag in the forward passes (Mirai's forward shading used exactly this): .a > 0 = camera in water
    if (CausticsParameters.a > 0.0) return true;
#endif
#ifdef CAMERA_IS_UNDERWATER_UNIFORM
    // same test as Mirai's water pass (any value above 0), not only a clean 1.0
    if (CameraIsUnderwater.x > 0.0) return true;
    // second engine signal (the one Mirai's volume pass uses): .x > 0 = camera in water
    if (CameraUnderwaterAndWaterSurfaceBiasAndFalloff.x > 0.0) return true;
#if UW_DETECT_FLAG_ONLY
    return false;
#endif
#endif
    bool byStart = FogAndDistanceControl.r < UW_DETECT_START_MAX;
#if UW_DETECT_END_ENABLED
    byStart = byStart || (FogAndDistanceControl.r < UW_DETECT_END_START && FogAndDistanceControl.g < UW_DETECT_END_MAX);
#endif
    return byStart;
}

// Must run once before calcSkyColor() / applyAerialFog().
void initAtmosphere() {
    setupAtmosphere(SunDir.xyz, 1.0 - clamp01(SunColor.r), isUnderwaterFog() ? 1.0 : 0.0);
}

// 0 = no fog, 1 = fully fogged.
float calcFogAmount(float worldDist, vec3 viewDir) {
    // under water: how much of the colour is lost to the medium (physically based, lib/water_medium.glsl)
    if (isUnderwaterFog()) {
        return 1.0 - waterAvg(waterTransmittance(worldDist));
    }
    // thicker haze along the ground than when looking up through the atmosphere
    float density = mix(AERIAL_FOG_DENSITY, AERIAL_FOG_DENSITY_RAIN, gWet)
        / (1.0 + max(viewDir.y, 0.0) * 3.0);
    float aerial = 1.0 - exp(-max(worldDist - AERIAL_FOG_START * (1.0 - gWet), 0.0) * density);
    return aerial;
}

// Colour of the haze: the sky seen along the (horizon clamped) view direction.
vec3 calcAerialColor(vec3 viewDir) {
    if (isUnderwaterFog()) {
        return waterFogColor(viewDir);
    }
    vec3 d = viewDir;
    d.y = max(d.y, 0.0);
    return hdrLimit(calcSkyColor(d), HDR_REFL_MAX);
}

// Aerial perspective on a surface at distance dist, seen in direction viewDir.
vec3 applyAerial(vec3 color, vec3 viewDir, float dist) {
    if (isUnderwaterFog()) {
        return applyWaterFog(color, dist, viewDir);      // same function the water pass uses from outside
    }
    vec3 w = atmAerialWeight(viewDir, AERIAL_DEPTH, calcFogAmount(dist, viewDir));
    vec3 haze = toLinear(w);
    return color * (1.0 - haze) + skyToScene(haze);   // aerial only, no fog at the render edge
}

// Sky for pixels with no geometry.
// Sky + sun / moon disc exactly as seen from above the water (also used for the Snell window under water,
// where the camera flag would otherwise switch the atmosphere to its under-water look).
vec3 calcOpenSkyColor(vec3 viewDir) {
    float uwSaved = gUw;
    gUw = 0.0;
    vec3 sky = calcSkyColor(viewDir);
    gUw = uwSaved;
    // the glow is part of the atmosphere; the disc is only added to the sky itself (not to reflections,
    // those already have the specular glint). Clouds are composited over it.
    float c = dot(viewDir, gLig);
    float above = smoothstep(-0.01, 0.01, viewDir.y);
    vec3 disc = atmSunlightColor(gLig) * SUN_DISC_BRIGHT * smoothstep(0.99950, 0.99970, c)
        + ATM_MOON_TINT * MOON_DISC_BRIGHT * smoothstep(0.99965, 0.99978, -c)
            * clamp(-gLig.y * 10.0, 0.0, 1.0);
    return sky + disc * above * (1.0 - gWet);
}

// Sky for pixels with no geometry.
vec3 calcSkyOrFogColor(vec3 viewDir) {
    if (isUnderwaterFog()) {
        return waterFogColor(viewDir);
    }
    return calcOpenSkyColor(viewDir);
}

// worldPos is camera relative.
vec3 applyAerialFog(vec3 color, vec3 worldPos) {
    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    initAtmosphere();
    return applyAerial(color, viewDir, dist);
}

#endif
