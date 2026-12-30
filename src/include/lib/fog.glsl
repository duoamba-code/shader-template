#ifndef FOG_INCLUDED
#define FOG_INCLUDED

#include "common.glsl"
#include "atmosphere.glsl"
#include "water.glsl"

// Aerial perspective fog (baked atmosphere). Needs uniforms: SunDir, SunColor, FogColor, FogAndDistanceControl, RenderChunkFogAlpha
// Langit / pantulan langit ada di sky_view.glsl.

// Camera under water = the engine's water fog: fog start 0. The threshold used to be 1e-4 (exact zero only); if a game
// version / biome leaves a small non zero start the whole under water look (fog, window, caustics, shafts) switches off.
// UW_DETECT_START_MAX: fog start (blocks) below which the camera counts as under water. Normal air fog starts much further out.
// UW_DETECT_END_MAX: optional, > 0 also accepts a fog END below it while the start is below UW_DETECT_END_START (0 = off).
#define UW_DETECT_START_MAX 0.05
#define UW_DETECT_END_ENABLED 0   // 1 = also use the fog end (UW_DETECT_END_MAX)
#define UW_DETECT_END_MAX 0.0
#define UW_DETECT_END_START 8.0
// Camera under water, like Mirai (deferred_water.glsl): the engine uniform CameraIsUnderwater.r. A pass that declares the uniform
// defines UW_CAMERA_UNIFORM before including this file. The fog start test stays as a second source (OR) for game versions where
// the uniform is not filled; the camera state is the same for the whole frame, there is no per pixel guess.
// Per pixel medium override (Mirai: a pixel that is not in the water body gets air shading even when the camera is under water).
// Set by a pass around the shading of such a pixel; default false = nothing changes.
bool g_airOnly = false;

bool isUnderwaterFog() {
    if (g_airOnly) return false;   // this pixel is air (the final pass sets it for the sky and everything outside the water body)
#if UW_CAMERA_UNIFORM
    if (CameraIsUnderwater.r > 0.0) return true;
#endif
    bool byStart = FogAndDistanceControl.r < UW_DETECT_START_MAX;
#if UW_DETECT_END_ENABLED
    byStart = byStart || (FogAndDistanceControl.r < UW_DETECT_END_START && FogAndDistanceControl.g < UW_DETECT_END_MAX);
#endif
#if UW_CAMERA_UNIFORM
    // fix 268: kabut End mulai dari 0 terbaca sebagai bawah air (nebula hilang). Di End hanya percaya CameraIsUnderwater.
    byStart = byStart && !isEndworld(FogSkyBlend.g);
#endif
    return byStart;
}

// Must run once before calcSkyColor() / applyAerialFog().
void initAtmosphere() {
    setupAtmosphere(SunDir.xyz, 1.0 - clamp01(SunColor.r), 0.0);
}

// Aerial perspective on a surface at distance dist, seen in direction viewDir.
vec3 applyAerial(vec3 color, vec3 viewDir, float dist) {
    if (isUnderwaterFog()) {
        return waterFog(color, dist, viewDir);
    }
    return atmAerial(color, viewDir, dist);
}

// worldPos is camera relative.
vec3 applyAerialFog(vec3 color, vec3 worldPos) {
    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    initAtmosphere();
    return applyAerial(color, viewDir, dist);
}

#endif
