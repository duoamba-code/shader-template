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
#define CAUSTIC_MAX 6.0
#define CAUSTIC_CONTRAST 1.8       // 1 = as the atlas, higher = brighter lines on darker gaps
#define CAUSTIC_MEAN 0.10          // mean of min(a,b)^2 for layers 2 + 5 (measured on the atlas)

// layer B moves like wave layer 1 (direction WAVE_WIND + 0.45), expressed in its own rotated uv space
vec2 causticDriftB(float t) {
    vec2 dir = vec2(cos(WAVE_WIND + 0.45), sin(WAVE_WIND + 0.45));
    return mat2(0.8, 0.6, -0.6, 0.8) * dir * (CAUSTIC_SPEED_B * WAVE_SPEED * t / CAUSTIC_SCALE_B);
}

#define CAUSTIC_INTENSITY 0.6      // overall caustic strength: surfaces, bed and underwater rays

// Direction the sun travels inside the water (lightDir points TOWARDS the light), kept away from horizontal.
vec3 sunRayInWater(vec3 lightDir) {
    vec3 rs = refract(-lightDir, vec3(0.0, 1.0, 0.0), 1.0 / WATER_IOR);
    rs.y = min(rs.y, -0.15);
    return rs;
}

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
    float om = sqrt(9.81 * k) * CAUSTIC_G_SPEED * WAVE_SPEED;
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
