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

// Debug: 1 = tint the ambient pass by detected dimension branch
// (overworld = none, nether = red, end = magenta). If the screen flashes red/magenta at night
// while moving, the dimension detection (FogSkyBlend.g) is the flicker source.
#define DEBUG_DIMENSION_TINT 0

float clamp01(float x) { return clamp(x, 0.0, 1.0); }
vec3 clamp01(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }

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

// FogSkyBlend.g encodes the dimension as roughly 0.1 / 0.2 / 0.3.
// Anything unrecognised is treated as the overworld so lighting never turns off.
bool isNetherworld(float val) { return val > 0.15 && val < 0.25; }
bool isEndworld(float val) { return val > 0.25 && val < 0.35; }
bool isOverworld(float val) { return !isNetherworld(val) && !isEndworld(val); }

#endif
