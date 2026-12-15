#ifndef FORWARD_SHADING_INCLUDED
#define FORWARD_SHADING_INCLUDED

// Needs these uniforms declared by the including shader:
//   DirectionalLightSourceWorldSpaceDirection, FogSkyBlend, AmbientLightParams,
//   FogColor, FogAndDistanceControl, RenderChunkFogAlpha

#include "common.glsl"
#include "ambient.glsl"
#include "direct_light.glsl"
#include "fog.glsl"

// Shading shared by every forward (non-deferred) material.
// mers.r = metalness, mers.g = emissive, mers.b = roughness, mers.a = subsurface.
// f0 / roughness / subsurface are available for your own specular model.
vec3 applyForwardShading(
    vec4 mers,
    vec3 f0,
    vec4 albedo,
    vec3 worldPos,
    vec3 normal,
    vec3 lightColor,
    vec3 alwaysLit,
    vec3 scatterColor,
    vec3 absorbColor,
    vec2 lightmap
) {
    vec3 blockAmbient = clamp(swLightColor(lightColor, lightmap.r), 0.0, 1.0)
        * BLOCK_AMBIENT_MULTIPLIER;

    albedo.rgb *= (1.0 - mers.r);

    vec3 outColor = vec3(0.0);

    if (isOverworld(FogSkyBlend.g)) {
        outColor = calcAmbientLightOverworld(albedo, blockAmbient, scatterColor, lightmap.g);
        outColor += calcDirectionalLight(
            albedo.rgb,
            worldPos,
            normal,
            DirectionalLightSourceWorldSpaceDirection.xyz,
            absorbColor,
            lightmap.g
        );
    } else if (isNetherworld(FogSkyBlend.g)) {
        outColor = calcAmbientLightNether(albedo, blockAmbient);
    } else if (isEndworld(FogSkyBlend.g)) {
        outColor = calcAmbientLightEnd(albedo, blockAmbient);
    }

    outColor += alwaysLit;
    return applyDistanceFog(outColor, length(worldPos));
}

#endif
