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
#define CAUSTIC_SCALE_A 8.0        // blocks per tile of layer A
#define CAUSTIC_SCALE_B 6.0
// drift in blocks/s, the same as the two largest wave layers in water_waves.glsl (times WAVE_SPEED)
#define CAUSTIC_SPEED_A 1.5
#define CAUSTIC_SPEED_B 1.1
#define CAUSTIC_DISPERSION 0.006   // uv offset between red and blue
#define CAUSTIC_COLOR_KEEP 0.5     // 0 = white caustics, 1 = full colour dispersion (a strong colour split looks magenta / green)
#define CAUSTIC_MAX 6.0
#define CAUSTIC_CONTRAST 1.8       // 1 = as the atlas, higher = brighter lines on darker gaps
#define CAUSTIC_MEAN 0.10          // mean of min(a,b)^2 for layers 2 + 5 (measured on the atlas)

// layer B moves like wave layer 1 (direction WAVE_WIND + 0.45), expressed in its own rotated uv space
vec2 causticDriftB(float t) {
    vec2 dir = vec2(cos(WAVE_WIND + 0.45), sin(WAVE_WIND + 0.45));
    return mat2(0.8, 0.6, -0.6, 0.8) * dir * (CAUSTIC_SPEED_B * WAVE_SPEED * t / CAUSTIC_SCALE_B);
}

#define CAUSTIC_INTENSITY 0.6      // overall caustic strength: surfaces, bed and underwater rays

// cu = position on the water surface the light passed through (absolute blocks), t = seconds,
// fw = size of one pixel in blocks (distance fade: the atlas has no mip maps).
vec3 waterCaustics(vec2 cu, float t, float fw) {
    int tile = textureSize(s_CausticsTexture, 0).x;
    float ca = cos(WAVE_WIND);
    float sa = sin(WAVE_WIND);
    vec2 qa = mat2(ca, -sa, sa, ca) * cu / CAUSTIC_SCALE_A - vec2(CAUSTIC_SPEED_A * WAVE_SPEED * t / CAUSTIC_SCALE_A, 0.0);
    vec2 qb = mat2(0.8, 0.6, -0.6, 0.8) * cu / CAUSTIC_SCALE_B + vec2(0.37, 0.61)
            - causticDriftB(t);
    // three explicit taps (no dynamic vector indexing: that misbehaves on some mobile compilers)
    vec2 oR = vec2(-CAUSTIC_DISPERSION, 0.0);
    vec2 oB = vec2( CAUSTIC_DISPERSION, 0.0);
    float mR = min(atlasBilinear(qa + oR, CAUSTIC_LAYER_A, ivec2(0), tile).r,
                   atlasBilinear(qb + oR, CAUSTIC_LAYER_B, ivec2(0), tile).r);
    float mG = min(atlasBilinear(qa, CAUSTIC_LAYER_A, ivec2(0), tile).r,
                   atlasBilinear(qb, CAUSTIC_LAYER_B, ivec2(0), tile).r);
    float mB = min(atlasBilinear(qa + oB, CAUSTIC_LAYER_A, ivec2(0), tile).r,
                   atlasBilinear(qb + oB, CAUSTIC_LAYER_B, ivec2(0), tile).r);
    vec3 r = vec3(mR * mR, mG * mG, mB * mB);
    r = 0.25 + 0.75 * r / CAUSTIC_MEAN;
    // keep the caustic close to neutral white: the channels may differ only by a limited amount around their mean
    float lum = dot(r, vec3(0.3333));
    r = mix(vec3(lum), r, CAUSTIC_COLOR_KEEP);
    r = max(vec3(1.0) + (r - vec3(1.0)) * CAUSTIC_CONTRAST, vec3(0.35));
    float k = (1.0 - smoothstep(0.3, 1.2, fw)) * CAUSTIC_INTENSITY;
    return clamp(mix(vec3(1.0), r, k), vec3(0.0), vec3(CAUSTIC_MAX));
}

// Direction the sun travels inside the water (lightDir points TOWARDS the light), kept away from horizontal.
vec3 sunRayInWater(vec3 lightDir) {
    vec3 rs = refract(-lightDir, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR);
    rs.y = min(rs.y, -0.15);
    return rs;
}

// Cheap single channel version for the volumetric march (2 bilinear fetches, no dispersion).
// fw = blur size in blocks: the pattern fades out with it (deeper = softer).
float waterCausticsLite(vec2 cu, float t, float fw) {
    int tile = textureSize(s_CausticsTexture, 0).x;
    float ca = cos(WAVE_WIND);
    float sa = sin(WAVE_WIND);
    vec2 qa = mat2(ca, -sa, sa, ca) * cu / CAUSTIC_SCALE_A - vec2(CAUSTIC_SPEED_A * WAVE_SPEED * t / CAUSTIC_SCALE_A, 0.0);
    vec2 qb = mat2(0.8, 0.6, -0.6, 0.8) * cu / CAUSTIC_SCALE_B + vec2(0.37, 0.61)
            - causticDriftB(t);
    float m = min(atlasBilinear(qa, CAUSTIC_LAYER_A, ivec2(0), tile).r,
                  atlasBilinear(qb, CAUSTIC_LAYER_B, ivec2(0), tile).r);
    float r = 0.25 + 0.75 * m * m / CAUSTIC_MEAN;
    return min(mix(1.0, r, (1.0 - smoothstep(0.3, 1.2, fw)) * CAUSTIC_INTENSITY), CAUSTIC_MAX);
}

#endif
