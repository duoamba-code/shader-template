#ifndef GODRAYS_INCLUDED
#define GODRAYS_INCLUDED

#include "common.glsl"
#include "space_transf.glsl"

// Screen space light shafts.
//
// From every pixel we walk towards the sun on screen and collect the open sky found on the way,
// weighted by how close that sky is to the sun. Leaves and blocks cut the light, so gaps between
// them turn into streaks. No glow is added where the whole path is blocked.
// Limit of a screen space method: shafts fade out when the sun leaves the screen.

#define GODRAY_STRENGTH 1.6          // overall intensity (multiplies the sun light colour)
#define GODRAY_SAMPLES 48
#define GODRAY_LENGTH 0.85           // share of the way to the sun that is marched
#define GODRAY_SOURCE_FALLOFF 3.5    // higher = only sky very close to the sun emits light
#define GODRAY_SKY_AMOUNT 0.3        // strength on sky pixels (terrain = 1)

vec3 calcGodrays(
    sampler2D depthTex,
    vec2 uv,
    vec2 fragCoord,
    vec3 viewDir,
    vec3 sunDir,
    vec3 sunColor,
    float amount,
    float dist,
    bool isSky
) {
    float c = dot(viewDir, sunDir);
    if (c <= 0.0 || amount <= 0.0) return vec3(0.0);

    vec4 clip = u_viewProj * vec4(sunDir * 1000.0, 1.0);
    if (clip.w <= 0.0) return vec3(0.0);
    vec2 sunUV = viewToProj(sunDir * 1000.0, u_viewProj).xy;

    vec2 outside = max(max(-sunUV, sunUV - 1.0), vec2(0.0));
    float onScreen = 1.0 - smoothstep(0.0, 0.35, length(outside));
    if (onScreen <= 0.0) return vec3(0.0);

    vec2 size = vec2(textureSize(depthTex, 0));
    vec2 aspect = vec2(size.x / size.y, 1.0);
    vec2 delta = (sunUV - uv) * GODRAY_LENGTH / float(GODRAY_SAMPLES);
    // fixed per pixel offset: hides banding without changing from frame to frame
    float jitter = fract(52.9829189 * fract(dot(fragCoord, vec2(0.06711056, 0.00583715))));

    float light = 0.0;
    for (int i = 0; i < GODRAY_SAMPLES; i++) {
        vec2 p = uv + delta * (float(i) + jitter);
        if (any(lessThan(p, vec2(0.0))) || any(greaterThan(p, vec2(1.0)))) continue;
        float sky = step(0.99999, sampleDepth(depthTex, p));
        light += sky * exp(-length((p - sunUV) * aspect) * GODRAY_SOURCE_FALLOFF);
    }
    light /= float(GODRAY_SAMPLES);

    float phase = c * c * c;
    // nearby surfaces have little air in front of them
    float air = isSky ? GODRAY_SKY_AMOUNT : smoothstep(1.0, 20.0, dist);
    return sunColor * (light * phase * air * onScreen * amount * GODRAY_STRENGTH);
}

#endif
