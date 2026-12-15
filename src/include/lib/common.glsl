#ifndef COMMON_INCLUDED
#define COMMON_INCLUDED

#define EPS_4 1e-4
#define EPS_5 1e-5
#define EPS_6 1e-6

#define PI 3.14159265359
#define HALF_PI 1.57079632679
#define INV_PI 0.31830988618

#define LUMA_REC709 vec3(0.2126, 0.7152, 0.0722)
#define MIDDLE_GRAY 0.18

#define AMBIENT_LIGHT_MULTIPLIER 1.0
#define SKY_AMBIENT_MULTIPLIER 1.0
#define BLOCK_AMBIENT_MULTIPLIER 1.0
#define EMISSIVE_MATERIAL_INTENSITY 1.5

// ---- PBR tunables -------------------------------------------------------
#define SPECULAR_INTENSITY 1.0       // multiplier for all specular (direct + ambient)
#define MIN_ROUGHNESS 0.2            // lower = sharper but flickers more with TAA
#define SPECULAR_MAX 6.0             // hard cap per light, kills TAA fireflies

// ---- Normal-map relief / lighting tunables ------------------------------
#define NORMAL_STRENGTH 1.25         // >1 exaggerates normal / height maps
#define USE_VANILLA_AO 0             // 0 = vanilla AO removed (ambient + specular occlusion)
#define DIRECT_DIFFUSE_LAMBERT 1     // 1 = true Lambert on the normal-mapped normal, 0 = soft wrap
#define RELIEF_BLOCK_STRENGTH 0.85   // how strongly bumps facing away from the light block it
#define SHADOW_LAMBERT_STRENGTH 0.55 // sky ambient inside shadow is multiplied by Lambert (0 = off)
#define HEMI_AMBIENT_STRENGTH 0.45   // normal-based sky ambient (replaces vanilla face shading)

// Debug: 1 = tint the ambient pass by detected dimension branch
// (overworld = none, nether = red, end = magenta). If the screen flashes red/magenta at night
// while moving, the dimension detection (FogSkyBlend.g) is the flicker source.
#define DEBUG_DIMENSION_TINT 0

float clamp01(float x) { return clamp(x, 0.0, 1.0); }
vec3 clamp01(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }

// Vanilla AO is baked in the vertex color (corner AO + per-face shading). It is ignored unless
// USE_VANILLA_AO is 1; the hemisphere ambient replaces the per-face shading.
float vanillaAOTerm(float ao) {
#if USE_VANILLA_AO
    return ao;
#else
    return 1.0;
#endif
}

float linearstep(float edge0, float edge1, float x) {
    return clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
}

#define DEFAULT_F0 vec3(0.04)
#define GLASS_F0 vec3(0.07)
#define WATER_F0 vec3(0.02)

float luminance(vec3 color) {
    return dot(color, LUMA_REC709);
}

float colorAvg(vec3 color) {
    return (color.r + color.g + color.b) / 3.0;
}

vec3 saturation(vec3 color, float val) {
    return mix(vec3(luminance(color)), color, val);
}

vec3 fromLinear(vec3 color) {
    color = max(color, vec3(0.0));
    return mix(
        12.92 * color,
        pow(color, vec3(1.0 / 2.4)) * 1.055 - 0.055,
        step(0.0031308, color)
    );
}

vec3 toLinear(vec3 color) {
    color = max(color, vec3(0.0));
    return mix(
        color * 0.07739938080495356,
        pow((color + 0.055) * 0.9478672985781990521327, vec3(2.4)),
        step(0.040449936, color)
    );
}

vec3 preExposeLighting(vec3 color, float luminance) {
    return color * (MIDDLE_GRAY / luminance + EPS_5);
}

vec3 unExposeLighting(vec3 color, float luminance) {
    return color / (MIDDLE_GRAY / luminance + EPS_5);
}

float sampleDepth(sampler2D depthtex, vec2 uv) {
#if TRANSPILE_TARGET__GLSL
    return textureLod(depthtex, uv, 0.0).r * 2.0 - 1.0;
#else
    return textureLod(depthtex, uv, 0.0).r;
#endif
}

// Dimension detection.
// FogSkyBlend.g is NOT a stable dimension id: at night it briefly lands in the Nether/End
// bands for a few frames, which switches lighting to the Nether (flat, bright, no direct
// light) or End (almost black) branch -> the flicker seen in-game.
// FORCE_OVERWORLD = 1 disables the detection and always uses overworld lighting.
// Set it to 0 only if you need real Nether/End lighting (expect flicker to come back).
#define FORCE_OVERWORLD 1

#if FORCE_OVERWORLD
bool isNetherworld(float val) { return false; }
bool isEndworld(float val) { return false; }
bool isOverworld(float val) { return true; }
#else
bool isNetherworld(float val) { return val > 0.15 && val < 0.25; }
bool isEndworld(float val) { return val > 0.25 && val < 0.35; }
bool isOverworld(float val) { return !isNetherworld(val) && !isEndworld(val); }
#endif

#endif
