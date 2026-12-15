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

    // Faces turned away from the light: the shadow map is unreliable at grazing angles (bias
    // fights the surface and flickers), so the sky exposure is used as an extra CAP there.
    // FIX: it used to REPLACE the shadow map (mix(skyExposure, shadow, facing)), so any shadow
    // cast by a wall / roof / tree was overwritten and direct light leaked into shadowed areas.
    // The shadow map now stays authoritative and skyExposure can only darken it, never brighten.
    float skyExposure = smoothstep(0.30, 0.94, skyLightmap);
    float facing = smoothstep(0.0, 0.25, dot(normal, lightDir));
    shadow = mix(min(skyExposure, shadow), shadow, facing);
    // no sky exposure (Nether / End / deep caves far from the shadow map) -> no sun/moon light
    shadow *= smoothstep(0.02, 0.25, skyLightmap);
    return shadow;
}

// Kirin's warm band where the light is neither fully lit nor fully in shadow (penumbra edges).
// Only while the sun is the light: absorbColor is dim at night.
#define PENUMBRA_BAND_COLOR vec3(0.10, 0.045, 0.02)

vec3 calcPenumbraBand(float sunF, float shadow, vec3 absorbColor) {
    float band = 4.0 * shadow * max(1.0 - shadow, sunF * (1.0 - sunF));
    float sunUp = smoothstep(0.12, 0.30, luminance(absorbColor));
    // FIX: no band where there is no direct light at all (faces turned away from the light),
    // otherwise it acts as a second, un-shadowed ambient term.
    float hasLight = smoothstep(0.0, 0.15, sunF);
    return PENUMBRA_BAND_COLOR * (band * sunUp * hasLight);
}

// Soft diffuse only (kept for callers that do not have PBR data).
vec3 calcDirectionalLight(
    vec3 albedo,
    vec3 worldPos,
    vec3 normal,
    vec3 lightDir,
    vec3 absorbColor,
    float skyLightmap
) {
    float shadow = calcDirectionalShadow(worldPos, normal, lightDir, skyLightmap);
    float sunF = diffuseSoft(normal, lightDir);
    return (absorbColor * sunF * shadow + calcPenumbraBand(sunF, shadow, absorbColor)) * albedo;
}

// Soft (wrapped) diffuse + GGX specular.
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
    float sunF = diffuseSoft(normal, lightDir);

    vec3 diffuse = diffuseColor * sunF;
    vec3 spec = specularGGX(normal, viewDir, lightDir, pbrRoughness(roughness), f0);

    return absorbColor * (diffuse + spec) * shadow
        + diffuseColor * calcPenumbraBand(sunF, shadow, absorbColor);
}

#endif
