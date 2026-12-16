#ifndef GODRAYS_INCLUDED
#define GODRAYS_INCLUDED

#include "common.glsl"
#include "space_transf.glsl"

// Sun glow + light weight screen space shafts.
//
// This pass is now only the SMALL, cheap part of the light: a bright core around the sun that fades
// out smoothly (sky), plus a short, 14 sample march towards the sun for the shafts that start at the
// edge of leaves / blocks right next to it. The long shafts through the air are done by the
// volumetric ray march in the lighting pass (lib/volumetric_rays.glsl), which has the real shadow map
// and a per frame jitter that the engine's temporal AA accumulates.
// Limit of a screen space method: shafts fade out when the sun leaves the screen.

#define GODRAY_STRENGTH 0.9          // intensity of the marched shafts (multiplies the sun light colour)
#define GODRAY_SAMPLES 14
#define GODRAY_LENGTH 0.30           // share of the way to the sun that is marched (short = small area)
#define GODRAY_SOURCE_FALLOFF 7.0    // higher = only sky very close to the sun emits light
#define GODRAY_PHASE_POWER 6.0       // higher = the shafts only exist when looking close to the sun
#define GODRAY_SKY_AMOUNT 0.6        // strength of the marched shafts on sky pixels (terrain = 1)
// Sun glow: bright centre, smooth fade. cos-angle based, so it also works when the sun is just off screen.
#define GODRAY_CORE_STRENGTH 2.2     // brightness of the centre (x sun colour)
#define GODRAY_CORE_SIZE 700.0       // higher = smaller core (700 ~ 3 degrees)
#define GODRAY_HALO_STRENGTH 0.28    // wide soft fade around the core
#define GODRAY_HALO_SIZE 55.0        // higher = smaller halo (55 ~ 11 degrees)
#define GODRAY_HALO_TERRAIN 0.25     // share of the halo that also lies over terrain (haze in front of it)
#define GODRAY_BLUE vec3(1.0)        // colour bias (luminance is kept); 1 = none
#define GODRAY_SKY_TINT 0.0          // 0 = pure sun colour (terrain AND sky), 1 = colour of the sky
#define GODRAY_SUN_SATURATION 1.25   // >1 keeps the warm sun colour from washing out to white over the sky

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

    // Colour: the SUN (warm by day, orange at dusk), on terrain and in the sky alike.
    float sunLum = dot(sunColor, vec3(0.2125, 0.7154, 0.0721));
    vec3 sunTint = max(mix(vec3(sunLum), sunColor, GODRAY_SUN_SATURATION), vec3(0.0));
    sunTint *= sunLum / max(dot(sunTint, vec3(0.2125, 0.7154, 0.0721)), 1e-4);   // keep the brightness
    vec3 skyChroma = skyHere / max(dot(skyHere, vec3(0.2125, 0.7154, 0.0721)), 1e-4);
    vec3 shaftColor = mix(sunTint, skyChroma * sunLum, GODRAY_SKY_TINT);
    shaftColor *= GODRAY_BLUE / dot(GODRAY_BLUE, vec3(0.2125, 0.7154, 0.0721));

    // --- sun glow: bright centre that fades out smoothly (angle based, 1 - cos ~ angle^2 / 2) ---
    float a2 = 1.0 - c;
    float core = exp(-a2 * GODRAY_CORE_SIZE);
    float halo = exp(-a2 * GODRAY_HALO_SIZE);
    float glow = isSky
        ? core * GODRAY_CORE_STRENGTH + halo * GODRAY_HALO_STRENGTH
        : halo * GODRAY_HALO_STRENGTH * GODRAY_HALO_TERRAIN * smoothstep(1.0, 20.0, dist);
    vec3 result = shaftColor * (glow * amount);

    // --- short march towards the sun: shafts that start at the edge of leaves / blocks near the sun ---
    vec4 clip = u_viewProj * vec4(sunDir * 1000.0, 1.0);
    if (clip.w <= 0.0) return result;
    vec2 sunUV = viewToProj(sunDir * 1000.0, u_viewProj).xy;

    vec2 outside = max(max(-sunUV, sunUV - 1.0), vec2(0.0));
    float onScreen = 1.0 - smoothstep(0.0, 0.35, length(outside));
    if (onScreen <= 0.0) return result;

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

    float phase = pow(max(c, 0.0), GODRAY_PHASE_POWER);
    // nearby surfaces have little air in front of them
    float air = isSky ? GODRAY_SKY_AMOUNT : smoothstep(1.0, 20.0, dist);
    return result + shaftColor * (light * phase * air * onScreen * amount * GODRAY_STRENGTH);
}

#endif
