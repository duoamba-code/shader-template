#ifndef LIGHTING_INCLUDED
#define LIGHTING_INCLUDED

#include "common.glsl"

// Placeholder lighting model. Everything here is meant to be replaced.
//
// absorbColor  : color/intensity of the direct light (sun or moon)
// scatterColor : color/intensity of the sky ambient light
void calcBaseLighting(
    vec3 sunDir,
    vec3 moonDir,
    float norain,
    out vec3 absorbColor,
    out vec3 scatterColor
) {
    float day = smoothstep(0.0, 0.1, sunDir.y);
    float night = smoothstep(0.0, 0.1, moonDir.y);

    absorbColor = vec3(0.7) * day + vec3(0.08, 0.1, 0.16) * night;
    absorbColor *= mix(0.4, 1.0, norain);

    float daylight = smoothstep(-0.1, 0.2, sunDir.y);
    scatterColor = mix(vec3(0.06, 0.07, 0.12), vec3(0.5, 0.55, 0.65), daylight);
    scatterColor *= mix(0.6, 1.0, norain);
}

float diffuseLambert(vec3 n, vec3 l) {
    return clamp(dot(n, l), 0.0, 1.0);
}

#endif
