#ifndef WATER_CLASSIC_INCLUDED
#define WATER_CLASSIC_INCLUDED
// Waves and caustics of the earlier shader (fix 82), moved here unchanged:
//   waveNormal    : 4 tileable normal maps of the atlas (layer 0 of textures/rand.png), summed with different scale / rotation / speed
//   waterCaustic  : GERSTNER caustics (sum of 5 travelling waves, the light is focused by the Jacobian of the bent sun ray), no texture
// Needs s_CausticsTexture (declared here when the pass has not included caustics_atlas.glsl, which declares it with WorldOrigin).

#ifndef CAUSTICS_ATLAS_INCLUDED
SAMPLER2DARRAY(s_CausticsTexture);
#define CAUSTICS_SAMPLER_ONLY 1
#endif
#ifndef WAVE_WORLD_SIGN
#define WAVE_WORLD_SIGN -1.0
#endif
#define WAVE_SPEED 1.0            // water waves AND caustics
#define WAVE_WIND 0.5236          // wind direction in radians (30 deg)

// Bilinear fetch of one square tile (origin px, size px) of a layer, wrapped inside the tile:
// no bleeding into the neighbour tile, smooth even if the engine binds the texture with point sampling.
vec4 atlasBilinear(vec2 uv, int layer, ivec2 origin, int tile) {
    vec2 st = fract(uv) * float(tile) - 0.5;
    ivec2 i = ivec2(floor(st));
    vec2 f = st - vec2(i);
    // tile is a power of two (512 / 256 px of rand.png): a mask is the same as the modulo, without the integer divide
    int m = tile - 1;
    ivec2 w0 = (i + tile) & m;
    ivec2 w1 = (i + 1 + tile) & m;
    vec4 a = texelFetch(s_CausticsTexture, ivec3(origin + w0, layer), 0);
    vec4 b = texelFetch(s_CausticsTexture, ivec3(origin + ivec2(w1.x, w0.y), layer), 0);
    vec4 c = texelFetch(s_CausticsTexture, ivec3(origin + ivec2(w0.x, w1.y), layer), 0);
    vec4 d = texelFetch(s_CausticsTexture, ivec3(origin + w1, layer), 0);
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}


#define WAVE_ENABLED 1

// Fix 114: CALM WATER. One switch for the water waves AND the caustics (and what bends with them: the refraction, the mirror, the Snell window).
//   WATER_CALM 1: waves are WATER_CALM_WAVES times their height (0 = a flat surface), everything that moves runs at WATER_CALM_SPEED times its speed,
//   and the caustics focus WATER_CALM_CAUSTIC times as strongly (a soft, slow pattern instead of sharp racing lines). 0 = the full waves as before.
#define WATER_CALM 1
#define WATER_CALM_WAVES 0.0
#define WATER_CALM_SPEED 0.35
#define WATER_CALM_CAUSTIC 0.45
#if WATER_CALM
#define WAVE_AMP_K WATER_CALM_WAVES
#define WAVE_TIME_K WATER_CALM_SPEED
#define CAUSTIC_Q_K WATER_CALM_CAUSTIC
#else
#define WAVE_AMP_K 1.0
#define WAVE_TIME_K 1.0
#define CAUSTIC_Q_K 1.0
#endif
#define WAVE_LAYER 0              // layer of the caustics texture that holds the normal tiles
#define WAVE_HEIGHT 0.7           // wave height (preview slider "Tinggi gelombang", 0.2 .. 1.5)
#define WAVE_SLOPE 0.32           // slope scale (preview: g *= h * 0.32)
#define WAVE_FADE_START 70.0      // blocks: waves start to flatten
#define WAVE_FADE_END 220.0       // blocks: flat water (no mip maps in the atlas, so far waves would sparkle)


// one 256 px normal tile of the atlas (wrapped inside its own tile)
vec2 waveTile(vec2 uv, int sub) {
    int tile = textureSize(s_CausticsTexture, 0).x / 2;
    return atlasBilinear(uv, WAVE_LAYER, ivec2(sub & 1, sub >> 1) * tile, tile).rg * 2.0 - 1.0;
}

vec2 waveLayer(vec2 p, int sub, float size, float ang, float spd, float t) {
    float a = WAVE_WIND + ang;
    float c = cos(a);
    float sn = sin(a);
    mat2 M = mat2(c, -sn, sn, c);
    vec2 q = M * p / size - vec2(spd * WAVE_SPEED * t / size, 0.0);
    return waveTile(q, sub) * M;
}

// p = absolute world xz in blocks. Returns the perturbed normal of an upward facing surface.
vec3 waveNormal(vec2 p, float t) {
    vec2 g = waveLayer(p, 0, 17.0, 0.0, 1.5, t * WAVE_TIME_K) * 0.9
           + waveLayer(p, 1, 11.0, 0.45, 1.1, t * WAVE_TIME_K) * 0.7
           + waveLayer(p, 2, 6.5, -0.6, 0.85, t * WAVE_TIME_K) * 0.5
           + waveLayer(p, 3, 3.7, 1.1, 0.6, t * WAVE_TIME_K) * 0.35;
    g *= WAVE_HEIGHT * WAVE_SLOPE * WAVE_AMP_K;
    return normalize(vec3(-g.x, 1.0, -g.y));
}


// Smooth version for the refraction: the two big wave layers always, the two small fast ones scaled by (1 - soft).
vec3 waveNormalSoft(vec2 p, float t, float soft) {
    vec2 g = waveLayer(p, 0, 17.0, 0.0, 1.5, t * WAVE_TIME_K) * 0.9
           + waveLayer(p, 1, 11.0, 0.45, 1.1, t * WAVE_TIME_K) * 0.7
           + (waveLayer(p, 2, 6.5, -0.6, 0.85, t * WAVE_TIME_K) * 0.5
           +  waveLayer(p, 3, 3.7, 1.1, 0.6, t * WAVE_TIME_K) * 0.35) * (1.0 - soft);
    g *= WAVE_HEIGHT * WAVE_SLOPE * WAVE_AMP_K;
    return normalize(vec3(-g.x, 1.0, -g.y));
}

#define CAUSTIC_STRENGTH 1.0       // 0 = off
#define CAUSTIC_DIRECT_SHARE 0.75  // share of the pixel light that comes from the sun (only that part is modulated)
#define CAUSTIC_LAYER_A 2
#define CAUSTIC_LAYER_B 5
#define CAUSTIC_SCALE_A 8.0        // blocks per tile of layer A
#define CAUSTIC_SCALE_B 6.0
// drift in blocks/s, the same as the two largest wave layers in water_waves.glsl (times WAVE_SPEED)
#define CAUSTIC_SPEED_A 1.5
#define CAUSTIC_SPEED_B 1.1
#define CAUSTIC_MAX 6.0
#define CAUSTIC_CONTRAST 1.8       // 1 = as the atlas, higher = brighter lines on darker gaps
#define CAUSTIC_MEAN 0.10          // mean of min(a,b)^2 for layers 2 + 5 (measured on the atlas)

// layer B moves like wave layer 1 (direction WAVE_WIND + 0.45), expressed in its own rotated uv space
vec2 causticDriftB(float t) {
    vec2 dir = vec2(cos(WAVE_WIND + 0.45), sin(WAVE_WIND + 0.45));
    return mat2(0.8, 0.6, -0.6, 0.8) * dir * (CAUSTIC_SPEED_B * WAVE_SPEED * t / CAUSTIC_SCALE_B);
}

#define CAUSTIC_INTENSITY 0.6      // overall caustic strength: surfaces, bed and underwater rays


// ---- The ONE caustic function (surfaces, bed and the underwater shafts): GERSTNER caustics --------------------------------
// No texture. The surface is a sum of travelling waves eta = sum a_i cos(k_i . x - w_i t + p_i) (deep water dispersion
// w = sqrt(g k)). A sun ray that goes through the surface at x leaves it bent by the slope and lands at x + F grad(eta), so the
// light that falls on the bed is focused / spread by the Jacobian of that map: intensity = 1 / |det(I + F H)|, H = Hessian of
// eta. It is exact for the sum of waves (analytic derivatives, 5 sin / cos pairs) and becomes bright lines (det -> 0) where the
// waves fold the light together. Every wave is described by q = F a k^2 (how strongly it focuses, dimensionless), so the pattern
// does not depend on the water depth. The displacement F grad(eta) (in blocks) is returned as `slope`: it is what bends the
// picture of the bed (caustic refraction), so lines and refraction come from the SAME waves.
#define CAUSTIC_G_SPEED 0.35        // wave speed (1 = real deep water dispersion in blocks / s), times WAVE_SPEED
#define CAUSTIC_G_MEAN 1.25         // mean of 1 / |det| over the pattern (so that the light is only redistributed)
#define CAUSTIC_G_MIN_DET 0.14      // limits the brightness of the lines (1 / this = brightest line)
#define CAUSTIC_PATTERN_SCALE 0.5   // size of the caustic pattern: 1 = as before (waves of 2.6 .. 9 blocks), 0.5 = half the size (finer lines)

void causticWave(vec2 cu, float t, float L, float ang, float q, float ph, inout vec3 hess, inout vec2 disp) {
    float k = 6.2831853 / (L * CAUSTIC_PATTERN_SCALE);
    float a = WAVE_WIND + ang;
    vec2 kd = vec2(cos(a), sin(a));
    float om = sqrt(9.81 * k) * CAUSTIC_G_SPEED * WAVE_SPEED * WAVE_TIME_K;
    q *= CAUSTIC_Q_K;
    float phi = k * dot(kd, cu) - om * t + ph;
    float c = cos(phi);
    float sn = sin(phi);
    hess -= q * c * vec3(kd.x * kd.x, kd.x * kd.y, kd.y * kd.y);   // F * Hessian (xx, xy, zz)
    disp -= (q / k) * sn * kd;                                      // F * gradient = bed displacement in blocks
}

// cu = position on the water surface the light passed through (absolute blocks), t = seconds,
// fw = size of one pixel in blocks (distance fade), contrast: 1 = as is. slope = bed displacement (blocks, clamped to +-1).
float waterCausticSlope(vec2 cu, float t, float fw, float contrast, out vec2 slope) {
    vec3 h = vec3(0.0);
    vec2 d = vec2(0.0);
    causticWave(cu, t, 9.0, 0.00, 0.34, 0.0, h, d);
    causticWave(cu, t, 6.4, 0.75, 0.30, 1.3, h, d);
    causticWave(cu, t, 4.8, -0.9, 0.26, 2.9, h, d);
    causticWave(cu, t, 3.5, 1.70, 0.20, 4.1, h, d);
    causticWave(cu, t, 2.6, -2.0, 0.16, 5.5, h, d);
    float det = (1.0 + h.x) * (1.0 + h.z) - h.y * h.y;
    float r = (1.0 / max(abs(det), CAUSTIC_G_MIN_DET)) / CAUSTIC_G_MEAN;
    r = max(1.0 + (r - 1.0) * contrast, 0.35);
    float fade = 1.0 - smoothstep(0.3 * CAUSTIC_PATTERN_SCALE, 1.2 * CAUSTIC_PATTERN_SCALE, fw);   // far away the pattern is smaller than a pixel: fade it out (earlier when the pattern is finer)
    slope = clamp(d, vec2(-1.0), vec2(1.0)) * fade;
    return min(mix(1.0, r, fade * CAUSTIC_INTENSITY), CAUSTIC_MAX);
}

float waterCaustic(vec2 cu, float t, float fw, float contrast) {
    vec2 slope;
    return waterCausticSlope(cu, t, fw, contrast, slope);
}


#endif
