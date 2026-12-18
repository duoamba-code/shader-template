#ifndef WATER_CAUSTICS_INCLUDED
#define WATER_CAUSTICS_INCLUDED

#include "water_common.glsl"

// Caustics from the atlas: two caustic layers at different scale / rotation / drift are combined with
// min() (lines only where both have light), squared for contrast, with a small per channel offset
// for colour dispersion. Normalised to a mean of 1, so it only redistributes the light.
#define CAUSTIC_STRENGTH 1.0       // 0 = off
#define CAUSTIC_DIRECT_SHARE 0.75  // share of the pixel light that comes from the sun (only that part is modulated)
#define CAUSTIC_LAYER_A 2
#define CAUSTIC_LAYER_B 5
#define CAUSTIC_SCALE_A 13.0       // blocks per tile of layer A (larger = wider, softer lines; was 8)
#define CAUSTIC_SCALE_B 10.0       // (was 6)
// drift in blocks/s, the same as the two largest wave layers in water_waves.glsl (times WAVE_SPEED)
#define CAUSTIC_SPEED_A 1.5
#define CAUSTIC_SPEED_B 1.1
#define CAUSTIC_MAX 2.4            // brightest spot (was 6: hard white lines)
#define CAUSTIC_CONTRAST 1.1       // 1 = as the atlas, higher = brighter lines on darker gaps (was 1.8)
#define CAUSTIC_SOFT_ON 1          // 1 = the pattern is averaged over two taps (0 = off, sharp, cheaper)
#define CAUSTIC_SOFT 0.45          // blocks between the two taps
#define CAUSTIC_MEAN 0.10          // mean of min(a,b)^2 for layers 2 + 5 (measured on the atlas)

// layer B moves like wave layer 1 (direction WAVE_WIND + 0.45), expressed in its own rotated uv space
vec2 causticDriftB(float t) {
    vec2 dir = vec2(cos(WAVE_WIND + 0.45), sin(WAVE_WIND + 0.45));
    return mat2(0.8, 0.6, -0.6, 0.8) * dir * (CAUSTIC_SPEED_B * WAVE_SPEED * t / CAUSTIC_SCALE_B);
}

#define CAUSTIC_INTENSITY 0.5      // overall caustic strength: surfaces, bed and underwater rays

// Direction the sun travels inside the water (lightDir points TOWARDS the light), kept away from horizontal.
vec3 sunRayInWater(vec3 lightDir) {
    vec3 rs = refract(-lightDir, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR);
    rs.y = min(rs.y, -0.15);
    return rs;
}

// The ONE caustic function (surfaces, bed and the underwater shafts): two atlas layers at different scale /
// rotation / drift, min() of both (lines only where both have light), squared, normalised to a mean of 1.
// cu = position on the water surface the light passed through (absolute blocks), t = seconds,
// fw = size of one pixel in blocks (distance fade: the atlas has no mip maps), contrast: 1 = as the atlas.
// The raw pattern m (0..1): min() of both layers. The light (waterCausticShape) and the refraction of the bed (soft gradient of m,
// see deferred_mixed_resolution.glsl) are two different things made from the same field.
float waterCausticM1(vec2 cu, float t) {
    int tile = textureSize(s_CausticsTexture, 0).x;
    float ca = cos(WAVE_WIND);
    float sa = sin(WAVE_WIND);
    vec2 qa = mat2(ca, -sa, sa, ca) * cu / CAUSTIC_SCALE_A - vec2(CAUSTIC_SPEED_A * WAVE_SPEED * t / CAUSTIC_SCALE_A, 0.0);
    vec2 qb = mat2(0.8, 0.6, -0.6, 0.8) * cu / CAUSTIC_SCALE_B + vec2(0.37, 0.61)
            - causticDriftB(t);
    return min(atlasBilinear(qa, CAUSTIC_LAYER_A, ivec2(0), tile).r,
               atlasBilinear(qb, CAUSTIC_LAYER_B, ivec2(0), tile).r);
}

// Soft version: two taps on opposite sides, averaged BEFORE the squaring, so thin ridges melt into wide soft bands (SEUS look).
float waterCausticM(vec2 cu, float t) {
#if CAUSTIC_SOFT_ON
    vec2 o = vec2(0.82, 0.57) * CAUSTIC_SOFT;
    return 0.5 * (waterCausticM1(cu + o, t) + waterCausticM1(cu - o, t));
#else
    return waterCausticM1(cu, t);
#endif
}

// Light pattern from m: squared, normalised to a mean of 1.
float waterCausticShape(float m, float fw, float contrast) {
    float r = 0.25 + 0.75 * m * m / CAUSTIC_MEAN;
    r = max(1.0 + (r - 1.0) * contrast, 0.35);
    float k = (1.0 - smoothstep(0.3, 1.2, fw)) * CAUSTIC_INTENSITY;
    return min(mix(1.0, r, k), CAUSTIC_MAX);
}

float waterCaustic(vec2 cu, float t, float fw, float contrast) {
    return waterCausticShape(waterCausticM(cu, t), fw, contrast);
}

#endif
