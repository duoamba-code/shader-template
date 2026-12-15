#ifndef GODRAYS_INCLUDED
#define GODRAYS_INCLUDED

#include "common.glsl"
#include "space_transf.glsl"

// Screen space SUN BLOOM (no volumetric / ray-marched shafts).
//
// A glow around the sun that is added in the final scene pass: a tight core, a wide halo and a
// very soft outer glow, all functions of the angle between the pixel's view direction and the sun,
// so it is aspect-ratio correct and costs no ray marching.
//
// Screen-space part: the bloom fades out when the sun is covered by terrain / leaves / clouds
// of geometry. Visibility is read from the depth buffer around the sun's position on screen
// (9 taps, off screen counts as visible). Bloom also bleeds a little over terrain pixels, the way
// a camera bloom does.
//
// Needs u_viewProj (lib/bgfx_uniforms.glsl) and lib/space_transf.glsl.

#define SUNBLOOM_STRENGTH 2.0        // overall intensity (multiplies the sun light colour)
#define SUNBLOOM_CORE 0.45           // tight glow right around the sun
#define SUNBLOOM_CORE_FALLOFF 18.0   // higher = smaller core (1/radians)
#define SUNBLOOM_HALO 0.12           // wide halo
#define SUNBLOOM_HALO_SIZE 6.0       // higher = smaller halo (1/radians)
#define SUNBLOOM_OUTER 0.05          // very soft outer glow
#define SUNBLOOM_OUTER_FALLOFF 3.0
#define SUNBLOOM_TERRAIN_BLEED 0.6   // fraction of bloom that also covers terrain pixels
#define SUNBLOOM_OCCLUDER_RADIUS 0.025 // uv radius of the visibility taps around the sun

// 0..1: how much of the sun's surroundings is open sky on screen.
float sunBloomVisibility(sampler2D depthTex, vec2 sunUV) {
    if (any(lessThan(sunUV, vec2(0.0))) || any(greaterThan(sunUV, vec2(1.0)))) {
        return 1.0;
    }

    float vis = step(0.99999, sampleDepth(depthTex, sunUV));
    for (int i = 0; i < 8; i++) {
        float a = float(i) * 0.7853981634; // 2 * PI / 8
        vec2 p = sunUV + vec2(cos(a), sin(a)) * SUNBLOOM_OCCLUDER_RADIUS;
        float sky = 1.0;
        if (all(greaterThan(p, vec2(0.0))) && all(lessThan(p, vec2(1.0)))) {
            sky = step(0.99999, sampleDepth(depthTex, p));
        }
        vis += sky;
    }
    vis /= 9.0;
    return smoothstep(0.0, 1.0, vis);
}

// viewDir : normalized, camera relative view direction of this pixel
// sunDir  : normalized direction to the sun
// amount  : 0..1 (sun above the horizon, weather, ...)
// skyMask : 1 for sky pixels, 0 for terrain
vec3 calcSunBloom(
    sampler2D depthTex,
    vec3 viewDir,
    vec3 sunDir,
    vec3 sunColor,
    float amount,
    float skyMask
) {
    float c = dot(viewDir, sunDir);
    float facing = smoothstep(0.2, 0.5, c);
    if (facing <= 0.0 || amount <= 0.0) {
        return vec3(0.0);
    }

    vec4 clip = u_viewProj * vec4(sunDir * 1000.0, 1.0);
    float vis = 1.0;
    if (clip.w > 0.0) {
        vis = sunBloomVisibility(depthTex, viewToProj(sunDir * 1000.0, u_viewProj).xy);
    }

    // small angle: 1 - cos(t) ~ t^2 / 2
    float theta = sqrt(max(2.0 * (1.0 - c), 0.0));
    float halo = theta * SUNBLOOM_HALO_SIZE;
    float bloom = exp(-theta * SUNBLOOM_CORE_FALLOFF) * SUNBLOOM_CORE
        + SUNBLOOM_HALO / (1.0 + halo * halo)
        + exp(-theta * SUNBLOOM_OUTER_FALLOFF) * SUNBLOOM_OUTER;

    float cover = mix(SUNBLOOM_TERRAIN_BLEED, 1.0, skyMask);
    return sunColor * (bloom * facing * vis * cover * amount * SUNBLOOM_STRENGTH);
}

#endif
