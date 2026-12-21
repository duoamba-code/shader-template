#ifndef WATER_MIRROR_FINAL
// 1 = the mirror of the water surface seen from outside (SSR of the scene + sky + clouds) is made by the FINAL pass, at full resolution, from the lit scene
// of THIS frame (no previous frame, no temporal noise) and mixed into the frame with the Fresnel weight; the water pass then only adds the sun glint.
// 0 = the old way (the water pass blends a sky mirror over the frame).
#define WATER_MIRROR_FINAL 1
#endif
#ifndef WATER_WAVES_INCLUDED
#define WATER_WAVES_INCLUDED
// include setelah water_common.glsl
// ---- Water waves: normal map atlas ---------------------------------------------------------
// (fix 88: the four normal maps of layer 0 are gone, see below)
#define WAVE_ENABLED 1
// Fix 88: waves = "Caustic Photon - Gerstner-Voronoise" (tools/bake_water.py). Layer 0 (sampler 1) is the baked Gerstner field (R,G = slope, +-1), layer 3 holds the
// gradient of the baked Voronoise (R,G, +-WAVE_VN_GRAD_MAX uv units). Two Gerstner taps + two Voronoise gradient taps, no per pixel wave sum.
#define WAVE_GERSTNER_LAYER 0
#define WAVE_VORONOISE_LAYER 3
#define WAVE_VN_GRAD_MAX 6.0       // same as VN_GRAD_MAX in tools/bake_water.py
#define WAVE_GAIN_G 0.8            // HTML "Gelombang: Gerstner"
#define WAVE_GAIN_V 0.8            // HTML "Gelombang: Voronoise"
#define WAVE_VN_SLOPE 0.06         // HTML: gradient of the Voronoise x 0.06
#define WAVE_SCALE_A 0.055         // tile repeats every 1 / this blocks (18 blocks)
#define WAVE_SCALE_B 0.040
#define WAVE_SCALE_VA 0.040
#define WAVE_SCALE_VB 0.092
#define WAVE_VEL_A vec2(0.78, 0.45)    // drift in blocks / s (times WAVE_SPEED)
#define WAVE_VEL_B vec2(-0.30, 0.55)
#define WAVE_VEL_VA vec2(0.50, 0.30)
#define WAVE_VEL_VB vec2(-0.40, 0.28)
// Fix 84: the waves of the Snell window / the mirror seen from under water are looked up at a FIXED depth below the camera's ray, not where the ray
// crosses the real (or nominal) surface. That crossing point moves with the player's height (dist = (surface - camY) / ray.y), so the pattern slid
// when the player went up or down. Now the lookup is xz = ray.xz * (UW_SNELL_FIXED_DEPTH / ray.y) + world xz: it only depends on the view direction
// and the horizontal position, never on the height. 0 = old behaviour.
// Fix 85: the mirror of the surface seen from below (total reflection of the under water scene, SSR + the medium) is made by the FINAL pass for the pixels of the
// open sky window / total reflection zone (depth >= 1, ray going up), like WATER_MIRROR_FINAL does from above: the water pass has no lit scene colour, so it could
// only mirror the flat medium colour. There the water pass gives alpha 0. 0 = old (water pass mirror only, no SSR below the surface).
#ifndef UW_MIRROR_FINAL
#define UW_MIRROR_FINAL 1
#endif
#ifndef UW_SNELL_STATIC
#define UW_SNELL_STATIC 1
#endif
#ifndef UW_SNELL_FIXED_DEPTH
#define UW_SNELL_FIXED_DEPTH 6.0   // blocks (scale of the pattern: bigger = the waves look further away / smaller)
#endif
#define WAVE_FADE_START 70.0      // blocks: waves start to flatten
#define WAVE_FADE_END 220.0       // blocks: flat water (no mip maps in the atlas, so far waves would sparkle)


vec2 waveGerstner(vec2 uv) {
    int tile = textureSize(s_CausticsTexture, 0).x;
    return atlasBilinear(uv, WAVE_GERSTNER_LAYER, ivec2(0), tile).rg * 2.0 - 1.0;
}

vec2 waveVoronoiseGrad(vec2 uv) {
    int tile = textureSize(s_CausticsTexture, 0).x;
    return (atlasBilinear(uv, WAVE_VORONOISE_LAYER, ivec2(0), tile).rg * 2.0 - 1.0) * WAVE_VN_GRAD_MAX;
}

// p = absolute world xz in blocks. soft 0 = both Gerstner taps + both Voronoise gradients (the surface), soft 1 = only the big tap (refraction / mirror).
// Returns the perturbed normal of an upward facing surface.
vec3 waveNormalSoft(vec2 p, float t, float soft) {
    float ts = t * WAVE_SPEED;
    float k = 1.0 - soft;
    vec2 gA = waveGerstner((p - WAVE_VEL_A * ts) * WAVE_SCALE_A);
    vec2 gB = waveGerstner((p - WAVE_VEL_B * ts) * WAVE_SCALE_B + vec2(0.3, 0.7));
    vec2 g = (gA + k * gB) / (1.0 + k) * WAVE_GAIN_G;
    if (k > 0.001) {
        vec2 vA = waveVoronoiseGrad((p - WAVE_VEL_VA * ts) * WAVE_SCALE_VA);
        vec2 vB = waveVoronoiseGrad((p - WAVE_VEL_VB * ts) * WAVE_SCALE_VB + 0.4);
        g += (vA + 0.6 * vB) * (WAVE_VN_SLOPE * WAVE_GAIN_V * k);
    }
    return normalize(vec3(-g.x, 1.0, -g.y));
}

vec3 waveNormal(vec2 p, float t) {
    return waveNormalSoft(p, t, 0.0);
}

#endif
