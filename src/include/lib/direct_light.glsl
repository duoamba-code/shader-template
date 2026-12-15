#ifndef DIRECT_LIGHT_INCLUDED
#define DIRECT_LIGHT_INCLUDED

#include "common.glsl"
#include "shadow.glsl"
#include "lighting.glsl"

// Lambert diffuse with the game's shadow map. No specular, no subsurface.
vec3 calcDirectionalLight(
    vec3 albedo,
    vec3 worldPos,
    vec3 normal,
    vec3 lightDir,
    vec3 absorbColor,
    float skyLightmap
) {
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    float shadowDistFade = linearstep(
        shadowRange,
        max(0.0, shadowRange - min(shadowRange * 0.1, 8.0)),
        length(worldPos)
    );

    float shadow = calcShadowMap(worldPos, normal).r;
    shadow = mix(min(linearstep(0.9, 1.0, skyLightmap), shadow), shadow, shadowDistFade);

    return absorbColor * albedo * diffuseLambert(normal, lightDir) * shadow;
}

#endif
