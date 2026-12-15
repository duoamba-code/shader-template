#ifndef AMBIENT_INCLUDED
#define AMBIENT_INCLUDED

// Needs this uniform declared by the including shader:
//   AmbientLightParams

#include "common.glsl"

#define NETHER_AMBIENT_SCALE 10.0
#define END_AMBIENT_SCALE 0.25

// albedo.a carries the vanilla ambient occlusion term.
vec3 calcAmbientLightOverworld(
    vec4 albedo,
    vec3 blockAmbient,
    vec3 scatterColor,
    float skyLightmap
) {
    float ao = albedo.a * albedo.a;
    vec3 skyAmbient = scatterColor * skyLightmap * skyLightmap * SKY_AMBIENT_MULTIPLIER;

    vec3 ambientLight = albedo.rgb * max(skyAmbient * ao, vec3(AmbientLightParams.a * ao));
    ambientLight += albedo.rgb * blockAmbient * albedo.a;

    return ambientLight * AMBIENT_LIGHT_MULTIPLIER;
}

vec3 calcAmbientLightNether(vec4 albedo, vec3 blockAmbient) {
    vec3 ambientLight = albedo.rgb * vec3(AmbientLightParams.a * albedo.a * albedo.a
        * NETHER_AMBIENT_SCALE);
    ambientLight += albedo.rgb * blockAmbient * albedo.a;

    return ambientLight * AMBIENT_LIGHT_MULTIPLIER;
}

vec3 calcAmbientLightEnd(vec4 albedo, vec3 blockAmbient) {
    vec3 ambientLight = albedo.rgb * vec3(AmbientLightParams.a * albedo.a * albedo.a
        * END_AMBIENT_SCALE);
    ambientLight += albedo.rgb * blockAmbient * albedo.a;

    return ambientLight * AMBIENT_LIGHT_MULTIPLIER;
}

#endif
