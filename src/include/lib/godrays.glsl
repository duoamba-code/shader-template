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
#define GODRAY_SKY_AMOUNT 0.9        // strength on sky pixels (terrain = 1): shafts continue into the sky
#define GODRAY_BLUE vec3(1.0)        // colour bias of the shafts (luminance is kept); 1 = none. Was a blue bias.
#define GODRAY_SKY_TINT 0.0          // 0 = pure sun colour (terrain AND sky), 1 = shafts take the colour of the sky
#define GODRAY_SUN_SATURATION 1.25   // >1 keeps the warm sun colour from washing out to white over the blue sky

vec3 calcGodrays(
    sampler2D depthTex,
    vec2 uv,
    vec2 fragCoord,
    vec3 viewDir,
    vec3 sunDir,
    vec3 sunColor,
    float amount,
    float dist,
    bool isSky,
    vec3 skyHere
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
    // Shafts take the colour of the SUN (warm by day, orange at dusk), on terrain and in the sky alike.
    // The sky colour is only blended in if GODRAY_SKY_TINT > 0 (it made the shafts blue before).
    float sunLum = dot(sunColor, vec3(0.2125, 0.7154, 0.0721));
    vec3 sunTint = max(mix(vec3(sunLum), sunColor, GODRAY_SUN_SATURATION), vec3(0.0));
    sunTint *= sunLum / max(dot(sunTint, vec3(0.2125, 0.7154, 0.0721)), 1e-4);   // keep the brightness
    vec3 skyChroma = skyHere / max(dot(skyHere, vec3(0.2125, 0.7154, 0.0721)), 1e-4);
    vec3 shaftColor = mix(sunTint, skyChroma * sunLum, GODRAY_SKY_TINT);
    vec3 blue = GODRAY_BLUE / dot(GODRAY_BLUE, vec3(0.2125, 0.7154, 0.0721));
    shaftColor *= blue;
    return shaftColor * (light * phase * air * onScreen * amount * GODRAY_STRENGTH);
}

#endif
