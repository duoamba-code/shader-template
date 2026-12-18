#ifndef DIRECT_LIGHT_INCLUDED
#define DIRECT_LIGHT_INCLUDED

#include "common.glsl"
#include "shadow.glsl"
#include "lighting.glsl"
#include "pbr.glsl"

// Geometric (flat face) normal rebuilt from the depth / world position derivatives.
// MUST be called from uniform control flow (derivatives). Falls back to the mapped normal where
// the derivative normal is unreliable (silhouettes, far away, foliage).
vec3 calcGeometricNormal(vec3 worldPos, vec3 normalMap, vec3 viewDir) {
    vec3 ng = cross(dFdx(worldPos), dFdy(worldPos));
    float len = length(ng);
    if (!(len > 1e-9)) return normalMap;
    ng /= len;
    if (dot(ng, viewDir) < 0.0) ng = -ng;
    float valid = smoothstep(0.55, 0.8, dot(ng, normalMap));
    return normalize(mix(normalMap, ng, valid));
}

// Normal-map relief occlusion: bumps that face away from the light, on a face the light actually
// hits, block it. 1 = unblocked. This is what makes the height map read in direct light.
float calcReliefBlock(vec3 nMap, vec3 nGeo, vec3 lightDir) {
    float nlG = dot(nGeo, lightDir);
    float nlM = dot(nMap, lightDir);
    float r = clamp01(nlM / max(nlG, 0.15));
    return mix(1.0, smoothstep(0.0, 1.0, r), RELIEF_BLOCK_STRENGTH);
}

// Shadow term shared by diffuse and specular. `normal` should be the GEOMETRIC normal so that
// the normal map does not disturb the shadow map bias / offset.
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
// Only while the sun is the light (the moon is cool, see calcPenumbraBand).
#define PENUMBRA_BAND_COLOR vec3(0.12, 0.055, 0.02)

vec3 calcPenumbraBand(float sunF, float shadow, vec3 absorbColor) {
    // FIX (hidden second ambient): the old term max(1 - shadow, sunF * (1 - sunF)) was non-zero on every
    // fully lit face with a mid Lambert value, which added a constant warm fill to all lit surfaces.
    // Now it only exists where the shadow is really partial (the penumbra edge).
    float band = 4.0 * shadow * (1.0 - shadow);
    // warm light only: the sun (white-yellow) and the dusk sun (orange) have red > blue, the moon does not
    float sunUp = smoothstep(0.05, 0.40, absorbColor.r - absorbColor.b);
    // FIX: no band where there is no direct light at all (faces turned away from the light),
    // otherwise it acts as a second, un-shadowed ambient term.
    float hasLight = smoothstep(0.0, 0.15, sunF);
    return PENUMBRA_BAND_COLOR * (band * sunUp * hasLight);
}

// Translucent foliage (crops, grass, leaves, kelp): thin double sided quads. Mirai lit them with a wrapped diffuse on the front and
// light transmitted through the leaf on the back (subsurface). Without it the side turned away from the sun gets no direct light, is
// shadowed by its own quad in the shadow map and has its sky ambient cut by shadowLambertFactor: it looks missing.
#define FOLIAGE_WRAP 0.5            // wrap of the front side (0 = plain Lambert)
#define FOLIAGE_TRANSLUCENCY 0.55   // share of the sun that goes through the leaf to the back side (0 = off)

float wrapNorm(vec3 n, vec3 l, float w) {
    return clamp((dot(n, l) + w) / (1.0 + w), 0.0, 1.0);
}

// Lambert diffuse (normal-mapped) + GGX specular, with normal-map self shadowing.
//   diffuseColor : albedo * (1 - metalness)
//   f0           : mix(0.04, albedo, metalness)
//   normal       : normal-mapped normal      nGeo : geometric normal (calcGeometricNormal)
//   viewDir      : normalize(-worldPos)  (positions are camera relative)
// shadowOut / lambertOut feed shadowLambertFactor() for the sky ambient inside shadow.
vec3 calcDirectionalLightPBR(
    vec3 diffuseColor,
    vec3 f0,
    float roughness,
    vec3 worldPos,
    vec3 normal,
    vec3 nGeo,
    vec3 viewDir,
    vec3 lightDir,
    vec3 absorbColor,
    float skyLightmap,
    float subsurface,
    out float shadowOut,
    out float lambertOut
) {
    float shadowMap = calcDirectionalShadow(worldPos, nGeo, lightDir, skyLightmap);
    float shadow = shadowMap * calcReliefBlock(normal, nGeo, lightDir);
    float lambert = diffuseDirect(normal, lightDir);

    vec3 spec = specularGGX(normal, viewDir, lightDir, pbrRoughness(roughness), f0);

    vec3 transmitted = vec3(0.0);
    float lambertSky = lambert;
    float shadowSky = shadow;
    if (subsurface > 0.001) {
        // front: wrapped diffuse
        lambert = mix(lambert, wrapNorm(normal, lightDir, FOLIAGE_WRAP), subsurface);
        // back: light through the leaf. The shadow is looked up from the SUN side of the quad (offset along -nGeo), otherwise
        // the quad shadows itself and the back side stays black.
        float shadowT = calcDirectionalShadow(worldPos, -nGeo, lightDir, skyLightmap);
        transmitted = diffuseColor * (wrapNorm(-normal, lightDir, FOLIAGE_WRAP) * subsurface
            * FOLIAGE_TRANSLUCENCY * shadowT);
        // keep the sky ambient (shadowLambertFactor) from darkening foliage that is lit through the leaf
        lambertSky = mix(lambertSky, 1.0, subsurface * 0.85);
        shadowSky = max(shadow, shadowT * subsurface);
    }

    vec3 diffuse = diffuseColor * lambert;

    shadowOut = shadowSky;
    lambertOut = lambertSky;

    return absorbColor * (diffuse * shadow + transmitted + spec * shadow)
        + diffuseColor * calcPenumbraBand(lambert, shadow, absorbColor);
}

#endif
