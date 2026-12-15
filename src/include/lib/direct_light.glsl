#ifndef DIRECT_LIGHT_INCLUDED
#define DIRECT_LIGHT_INCLUDED

#include "common.glsl"
#include "shadow.glsl"
#include "lighting.glsl"
#include "pbr.glsl"

// Shadow term shared by diffuse and specular.
float calcDirectionalShadow(vec3 worldPos, vec3 normal, vec3 lightDir, float skyLightmap) {
    float shadowRange = ShadowFilterOffsetAndRangeFarAndMapSizeAndNormalOffsetStrength.y;
    float shadowDistFade = linearstep(
        shadowRange,
        max(0.0, shadowRange - min(shadowRange * 0.1, 8.0)),
        length(worldPos)
    );

    float shadow = calcShadowMap(worldPos, normal).r;
    // soft sky-light gate (was a steep 0.9..1.0 ramp on an 8-bit value, which shimmers)
    float skyGate = smoothstep(0.55, 0.95, skyLightmap);
    shadow = mix(min(skyGate, shadow), shadow, shadowDistFade);

    // fade out right at the terminator, where shadow-map bias fights the surface and flickers
    shadow *= smoothstep(0.0, 0.08, dot(normal, lightDir));
    // no sky exposure (Nether / End / deep caves far from the shadow map) -> no sun/moon light
    shadow *= smoothstep(0.02, 0.25, skyLightmap);
    return shadow;
}

// Lambert diffuse only (kept for callers that do not have PBR data).
vec3 calcDirectionalLight(
    vec3 albedo,
    vec3 worldPos,
    vec3 normal,
    vec3 lightDir,
    vec3 absorbColor,
    float skyLightmap
) {
    float shadow = calcDirectionalShadow(worldPos, normal, lightDir, skyLightmap);
    return absorbColor * albedo * diffuseLambert(normal, lightDir) * shadow;
}

// Lambert diffuse + GGX specular.
//   diffuseColor : albedo * (1 - metalness)
//   f0           : mix(0.04, albedo, metalness)
//   viewDir      : normalize(-worldPos)  (positions are camera relative)
vec3 calcDirectionalLightPBR(
    vec3 diffuseColor,
    vec3 f0,
    float roughness,
    vec3 worldPos,
    vec3 normal,
    vec3 viewDir,
    vec3 lightDir,
    vec3 absorbColor,
    float skyLightmap
) {
    float shadow = calcDirectionalShadow(worldPos, normal, lightDir, skyLightmap);
    float nDotL = diffuseLambert(normal, lightDir);

    vec3 diffuse = diffuseColor * nDotL;
    vec3 spec = specularGGX(normal, viewDir, lightDir, pbrRoughness(roughness), f0);

    return absorbColor * (diffuse + spec) * shadow;
}

#endif
