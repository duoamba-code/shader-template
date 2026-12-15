#ifndef GODRAYS_INCLUDED
#define GODRAYS_INCLUDED

#include "common.glsl"
#include "space_transf.glsl"

// Screen space god rays. Replaces the sun bloom of the atmosphere.
//
// Marches from the pixel towards the light on screen and counts how many samples hit sky
// (depth == 1). Light that gets through gaps in terrain / leaves therefore shows up as shafts.
// Needs u_viewProj (lib/bgfx_uniforms.glsl) and lib/space_transf.glsl.

#define GODRAY_STEPS 16
#define GODRAY_DENSITY 0.9     // how far towards the light the march reaches (0..1)
#define GODRAY_DECAY 0.93      // weight lost per step
#define GODRAY_STRENGTH 0.55
#define GODRAY_PHASE_POWER 5.0 // higher = rays only close to the light direction

vec3 calcGodrays(
    sampler2D depthTex,
    vec2 uv,
    vec3 viewDir,
    vec3 lightDir,
    vec3 lightColor,
    float amount,
    float jitter
) {
    float facing = dot(viewDir, lightDir);
    if (facing < 0.35 || amount <= 0.0) {
        return vec3(0.0);
    }

    // light position in screen space (camera relative world space, far away)
    vec4 clip = u_viewProj * vec4(lightDir * 1000.0, 1.0);
    if (clip.w <= 0.0) {
        return vec3(0.0);
    }
    vec2 lightUV = viewToProj(lightDir * 1000.0, u_viewProj).xy;

    vec2 stepVec = (lightUV - uv) * GODRAY_DENSITY / float(GODRAY_STEPS);
    vec2 pos = uv + stepVec * jitter;

    float lit = 0.0;
    float weight = 1.0;
    float weightSum = 0.0;
    for (int i = 0; i < GODRAY_STEPS; i++) {
        pos += stepVec;
        float sky = 1.0; // off screen counts as open sky
        if (all(greaterThan(pos, vec2(0.0))) && all(lessThan(pos, vec2(1.0)))) {
            sky = step(0.99999, sampleDepth(depthTex, pos));
        }
        lit += sky * weight;
        weightSum += weight;
        weight *= GODRAY_DECAY;
    }
    lit /= weightSum;

    float phase = pow(clamp(facing, 0.0, 1.0), GODRAY_PHASE_POWER);
    return lightColor * (lit * phase * GODRAY_STRENGTH * amount);
}

#endif
