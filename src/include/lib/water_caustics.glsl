#ifndef WATER_CAUSTICS_INCLUDED
#define WATER_CAUSTICS_INCLUDED

#include "water_common.glsl"
#include "water_waves.glsl"   // waveGerstner() (layer 0 of the atlas)

// Fix 88: caustics = "Caustic Photon - Gerstner-Voronoise (baked)", NO parallax (the pattern is a function of the absolute world xz only: not of the depth
// below the surface, not of the sun direction, not of the camera). The three baked caustic tiles (samplers 3, 6, 8 = layers 2, 5, 7 of rand.png, see
// tools/bake_water.py) are read with the caus() of the HTML: tile a at uv, b at uv * .62 + .31, c at uv * 1.7 - .17,
//     val = a * b * 1.8 + (a + b + c) * .2,  caustic = val ^ 1.5,
// three times with a small offset per colour channel (dispersion). The tiles drift (HTML scroll) and are warped by the Gerstner slope (layer 0).
#define CAUSTIC_STRENGTH 1.0       // 0 = off
#define CAUSTIC_DIRECT_SHARE 0.75  // share of the pixel light that comes from the sun (only that part is modulated)
#define CAUSTIC_LAYER_A 2          // sampler 3
#define CAUSTIC_LAYER_B 5          // sampler 6
#define CAUSTIC_LAYER_C 7          // sampler 8
#define CAUSTIC_TILE_SCALE 0.16    // HTML "Skala caustic": tile uv per block (the first tile repeats every 6.25 blocks)
#define CAUSTIC_TILE_MEAN 0.9343   // mean of val^1.5 over the pattern (printed by tools/bake_water.py): it only redistributes the light
#define CAUSTIC_DISP 0.005         // HTML "Dispersi warna" (uv)
#define CAUSTIC_DRIFT 0.05         // HTML tile scroll, uv / s (times WAVE_SPEED)
#define CAUSTIC_WARP 0.02          // uv shift of the tiles by the Gerstner slope (the pattern breathes); 0 = pure scroll
#define CAUSTIC_SLOPE_BLOCKS 1.5   // bed displacement (blocks) of a full Gerstner slope, returned as `slope`
#define CAUSTIC_MAX 6.0
#define CAUSTIC_CONTRAST 1.8       // 1 = as the tiles, higher = brighter lines on darker gaps
#define CAUSTIC_INTENSITY 0.6      // overall caustic strength: surfaces, bed and underwater rays

// Direction the sun travels inside the water (lightDir points TOWARDS the light), kept away from horizontal.
vec3 sunRayInWater(vec3 lightDir) {
    vec3 rs = refract(-lightDir, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR);
    rs.y = min(rs.y, -0.15);
    return rs;
}

float causticTile(vec2 uv, int layer) {
    return atlasBilinear(uv, layer, ivec2(0), textureSize(s_CausticsTexture, 0).x).r;
}

// the caus() of the HTML for ONE channel: q = tile uv, sh = drift of the three tiles
float causticVal(vec2 q, vec2 sh) {
    float a = causticTile(q + sh * vec2(1.0, 0.6), CAUSTIC_LAYER_A);
    float b = causticTile(q * 0.62 + 0.31 + sh * vec2(-0.8, 0.9), CAUSTIC_LAYER_B);
    float c = causticTile(q * 1.7 - 0.17 + sh * vec2(0.5, -1.0), CAUSTIC_LAYER_C);
    float val = a * b * 1.8 + (a + b + c) * 0.2;
    return pow(max(val, 1e-4), 1.5);
}

// cu = ABSOLUTE world xz in blocks (no parallax), t = seconds, fw = size of one pixel in blocks (distance fade), contrast: 1 = as is.
// Returns the light per colour channel (mean ~1). slope = bed displacement in blocks (the Gerstner slope, clamped to +-1): it bends the picture of the bed.
vec3 waterCausticRGB(vec2 cu, float t, float fw, float contrast, out vec2 slope) {
    vec2 q = cu * CAUSTIC_TILE_SCALE;
    vec2 sh = vec2(CAUSTIC_DRIFT * WAVE_SPEED * t);
    vec2 g = waveGerstner(q * 0.7 + vec2(0.021, 0.013) * (WAVE_SPEED * t));
    q += g * CAUSTIC_WARP;
    vec2 dd = vec2(1.0, 0.6) * CAUSTIC_DISP;
    vec3 r = vec3(causticVal(q - dd, sh), causticVal(q, sh), causticVal(q + dd, sh)) / CAUSTIC_TILE_MEAN;
    r = max(1.0 + (r - 1.0) * contrast, vec3(0.35));
    float fade = 1.0 - smoothstep(0.25, 1.0, fw);   // far away the lines are thinner than a pixel: fade the pattern out
    slope = clamp(g * CAUSTIC_SLOPE_BLOCKS, vec2(-1.0), vec2(1.0)) * fade;
    return min(mix(vec3(1.0), r, fade * CAUSTIC_INTENSITY), vec3(CAUSTIC_MAX));
}

// one channel, no warp, no dispersion: 3 fetches. Used where it is evaluated many times (the underwater shafts).
float waterCaustic(vec2 cu, float t, float fw, float contrast) {
    float r = causticVal(cu * CAUSTIC_TILE_SCALE, vec2(CAUSTIC_DRIFT * WAVE_SPEED * t)) / CAUSTIC_TILE_MEAN;
    r = max(1.0 + (r - 1.0) * contrast, 0.35);
    float fade = 1.0 - smoothstep(0.25, 1.0, fw);
    return min(mix(1.0, r, fade * CAUSTIC_INTENSITY), CAUSTIC_MAX);
}

#endif
