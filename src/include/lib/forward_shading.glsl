#ifndef FORWARD_SHADING_INCLUDED
#define FORWARD_SHADING_INCLUDED

// Needs these uniforms declared by the including shader:
//   DirectionalLightSourceWorldSpaceDirection, FogSkyBlend, AmbientLightParams,
//   FogColor, FogAndDistanceControl, RenderChunkFogAlpha, SunDir, SunColor

#include "common.glsl"
#include "ambient.glsl"
#include "direct_light.glsl"
#include "pbr.glsl"
#include "fog.glsl"

// Shading shared by every forward (non-deferred) material.
// mers.r = metalness, mers.g = emissive, mers.b = roughness, mers.a = subsurface.
// PBR: Lambert diffuse + GGX specular for the sun/moon, analytic ambient specular (env BRDF),
// metals get no diffuse and tint their reflections with the albedo. Emissive is added unlit.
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
    vec3 blockAmbient = adaptBlockLight(
        clamp(swLightColor(lightColor, lightmap.r), 0.0, 1.0) * BLOCK_AMBIENT_MULTIPLIER,
        scatterColor, lightmap.g);   // adaptive: lifts weak block light only where it is dark

    float metalness = clamp01(mers.r);
    float roughness = clamp01(mers.b);
    vec3 baseColor = albedo.rgb;
    vec3 specF0 = mix(DEFAULT_F0, baseColor, metalness);
    vec3 viewDir = normalize(-worldPos);

    albedo.rgb *= (1.0 - metalness);

    // derivatives: keep outside of any branch
    vec3 nGeo = calcGeometricNormal(worldPos, normal, viewDir);

    vec3 outColor = vec3(0.0);

    if (isOverworld(FogSkyBlend.g)) {
        float shadowOut, lambertOut;
        outColor = calcAmbientLightOverworld(albedo, blockAmbient, scatterColor, lightmap.g,
            normal);
        vec3 directLight = calcDirectionalLightPBR(
            albedo.rgb,
            specF0,
            roughness,
            worldPos,
            normal,
            nGeo,
            viewDir,
            DirectionalLightSourceWorldSpaceDirection.xyz,
            absorbColor,
            lightmap.g,
            mers.a,
            shadowOut,
            lambertOut
        );
#if defined(FORWARD_CAUSTIC_INCLUDED) && FORWARD_CAUSTIC
        if (isUnderwaterFog()) directLight *= forwardCaustic(worldPos);
#endif
        outColor += directLight;
        // shadow x Lambert on the sky ambient (keeps normal-map relief inside shadow)
        outColor += albedo.rgb * calcSkyAmbientOverworld(scatterColor, lightmap.g, normal)
            * (shadowLambertFactor(shadowOut, lambertOut, lightmap.g) - 1.0)
            * AMBIENT_LIGHT_MULTIPLIER;
        outColor += calcAmbientSpecular(
            specF0, pbrRoughness(roughness), normal, viewDir,
            scatterColor, blockAmbient, lightmap.g, albedo.a
        );
    } else if (isNetherworld(FogSkyBlend.g)) {
        outColor = calcAmbientLightNether(albedo, blockAmbient);
        outColor += calcAmbientSpecular(
            specF0, pbrRoughness(roughness), normal, viewDir,
            vec3(0.0), blockAmbient, 0.0, albedo.a
        );
    } else if (isEndworld(FogSkyBlend.g)) {
        outColor = calcAmbientLightEnd(albedo, blockAmbient);
        outColor += calcAmbientSpecular(
            specF0, pbrRoughness(roughness), normal, viewDir,
            vec3(0.0), blockAmbient, 0.0, albedo.a
        );
    }

    outColor += alwaysLit;
    if (isNetherworld(FogSkyBlend.g)) return netherFog(outColor, FogColor.rgb, length(worldPos), FogAndDistanceControl, 0.0);
    if (isEndworld(FogSkyBlend.g)) return outColor;
    return applyAerialFog(outColor, worldPos);
}

#endif
