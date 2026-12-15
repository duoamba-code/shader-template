#ifndef LIGHTING_INCLUDED
#define LIGHTING_INCLUDED

#include "common.glsl"

// absorbColor  : color/intensity of the direct light (sun or moon)
// scatterColor : color/intensity of the sky ambient light
//
// Stability notes (night flicker):
//  * sun and moon are cross-faded from ONE elevation signal (sunDir.y). The old code used two
//    independent smoothsteps, which both hit 0 around dusk/dawn and made the direct light drop
//    out / pop while the engine switched its light source.
//  * `norain` comes from SunColor.r, which is a color, not a 0..1 weather factor. It is clamped
//    here, because mix() extrapolates for values > 1 and used to push the light far above 1.
void calcBaseLighting(
    vec3 sunDir,
    vec3 moonDir,
    float norain,
    out vec3 absorbColor,
    out vec3 scatterColor
) {
    norain = clamp01(norain);

    float sunH = sunDir.y;
    float day = smoothstep(-0.06, 0.18, sunH);
    float night = (1.0 - day) * smoothstep(-0.06, 0.12, moonDir.y);
    // small floor so the moon never fully disappears while it is at the horizon
    night = max(night, (1.0 - day) * 0.35);

    vec3 sunColor = vec3(0.70, 0.68, 0.64);
    vec3 moonColor = vec3(0.07, 0.09, 0.15);

    // warm tint only near the horizon, and only while the sun is the dominant light
    float dusk = clamp01(1.0 - abs(sunH) * 4.0) * day;
    sunColor = mix(sunColor, vec3(0.80, 0.55, 0.38), dusk * 0.6);

    absorbColor = sunColor * day + moonColor * night;
    absorbColor *= mix(0.4, 1.0, norain);

    float daylight = smoothstep(-0.12, 0.25, sunH);
    scatterColor = mix(vec3(0.06, 0.07, 0.12), vec3(0.5, 0.55, 0.65), daylight);
    scatterColor *= mix(0.6, 1.0, norain);
}

float diffuseLambert(vec3 n, vec3 l) {
    return clamp(dot(n, l), 0.0, 1.0);
}

#endif
