#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FALLBACK_PASS
void main() {
    gl_Position = vec4(0.0);
}
#elif CAUSTICS_MULTIPLIER_PASS
in vec3 a_position;
void main() {
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, a_position.z, 1.0);
}
#else
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 0) out vec2 v_texcoord0;
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || DIRECTIONAL_LIGHTING_PASS
layout(location = 1) flat out vec3 v_scatterColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
layout(location = 2) flat out vec3 v_absorbColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
layout(location = 3) out vec2 v_projPos;
#endif

void main() {
    v_texcoord0 = a_texcoord0;
#if DIRECTIONAL_LIGHTING_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS
    v_absorbColor = absorbColor;
#endif
#if DIRECTIONAL_LIGHTING_PASS || SURFACE_RADIANCE_UPSCALE_PASS || DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
    v_projPos = a_position.xy * 2.0 - 1.0;
#endif
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS || DIRECTIONAL_LIGHTING_PASS
    v_scatterColor = scatterColor;
#endif
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, a_position.z, 1.0);
}
#endif
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#if FALLBACK_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(0.0);
}
#endif //FALLBACK_PASS

#if CAUSTICS_MULTIPLIER_PASS
out vec4 fragData0;
void main() {
    // The engine only runs this pass over the pixels inside a water body (the buffer is cleared to 1 elsewhere), so
    // R = 0 here is the water body mask. The lighting prepass forwards it to SpecularLighting.r, the final pass reads it.
    fragData0 = vec4(0.0, 1.0, 1.0, 1.0);
}
#endif //CAUSTICS_MULTIPLIER_PASS

// Direct light (sun / moon + shadow map) and emissive.
#if DIRECTIONAL_LIGHTING_PASS
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 FogSkyBlend;
uniform vec4 AmbientLightParams;

SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_CausticsMultiplier);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/materials.glsl"
#include "lib/space_transf.glsl"
#include "lib/direct_light.glsl"
#include "lib/ambient.glsl"

layout(location = 1) flat in vec3 v_scatterColor;
layout(location = 2) flat in vec3 v_absorbColor;
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;

layout(location = 0) out vec4 fragData0;
layout(location = 1) out vec4 fragData1;

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);

    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness,
        ivec2(gl_FragCoord.xy), 0) & 0xFFFFu;
    float emissive = float(data16.r & 0xFFu) / 255.0;
    float skyLightmap = float(data16.a & 0xFFu) / 255.0;

    vec4 data = texture(s_ColorMetalnessSubsurface, v_texcoord0);
    vec3 albedo = toLinear(data.rgb);
    float metalness = unpackMetalness(data.a);

    vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);

    // derivatives: computed before any branch
    vec3 viewDir = normalize(-worldPos);
    vec3 nGeo = calcGeometricNormal(worldPos, normal, viewDir);

    vec3 alwaysLit = albedo * emissive * EMISSIVE_MATERIAL_INTENSITY;

    fragData0 = vec4(0.0);
    // water body mask (0 = inside water, 1 = not), the same trick Mirai uses; read by the final pass as s_SpecularLighting.r
    fragData1 = vec4(texture(s_CausticsMultiplier, v_texcoord0).r, 0.0, 0.0, 1.0);

    if (depth < 1.0) {
        fragData0 = vec4(alwaysLit, 1.0);

        if (isOverworld(FogSkyBlend.g)) {
            float roughness = float(data16.r >> 8) / 255.0;
            vec3 f0 = mix(DEFAULT_F0, albedo, metalness);
            vec3 diffuseColor = albedo * (1.0 - metalness);
            vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;

            float shadow, lambert;
            fragData0.rgb += calcDirectionalLightPBR(
                diffuseColor,
                f0,
                roughness,
                worldPos,
                normal,
                nGeo,
                viewDir,
                lightDir,
                v_absorbColor,
                skyLightmap,
                shadow,
                lambert
            );

            // shadow x Lambert on the sky ambient: the ambient pass adds the full sky ambient,
            // this removes the part that a surface turned away from the light does not get.
            // Never larger than the sky ambient itself, so the total cannot go negative.
            fragData0.rgb += diffuseColor
                * calcSkyAmbientOverworld(v_scatterColor, skyLightmap, normal)
                * (shadowLambertFactor(shadow, lambert, skyLightmap) - 1.0)
                * AMBIENT_LIGHT_MULTIPLIER;
        }
    }
}
#endif //DIRECTIONAL_LIGHTING_PASS

// Sky ambient + block light.
#if DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS
uniform vec4 AmbientLightParams;
uniform vec4 FogSkyBlend;

SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
SAMPLER2D(s_SceneDepth);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);

#include "lib/materials.glsl"
#include "lib/space_transf.glsl"
#include "lib/ambient.glsl"
#include "lib/pbr.glsl"

layout(location = 1) flat in vec3 v_scatterColor;
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;

layout(location = 0) out vec4 fragData0;
layout(location = 1) out vec4 fragData1;
layout(location = 2) out vec4 fragData2;

void main() {
    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness,
        ivec2(gl_FragCoord.xy), 0) & 0xFFFFu;
    float skyLightmap = float(data16.a & 0xFFu) / 255.0;
    float vanillaAO = float(data16.a >> 8) / 255.0;
    vec4 rawBLightCol = vec4(data16.g >> 8, data16.g & 0xFFu,
        data16.b >> 8, data16.b & 0xFFu) / 255.0;

    vec3 blockAmbient = adaptBlockLight(
        rawBLightCol.rgb * rawBLightCol.a * BLOCK_AMBIENT_MULTIPLIER,
        v_scatterColor, skyLightmap);   // adaptive: lifts weak block light only where it is dark

    vec4 data = texture(s_ColorMetalnessSubsurface, v_texcoord0);
    float metalness = unpackMetalness(data.a);
    vec4 albedo = vec4(toLinear(data.rgb) * (1.0 - metalness), vanillaAO);

    vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
    vec3 ambientLight = vec3(0.0);

    if (isOverworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightOverworld(albedo, blockAmbient, v_scatterColor,
            skyLightmap, normal);
    } else if (isNetherworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightNether(albedo, blockAmbient);
    } else if (isEndworld(FogSkyBlend.g)) {
        ambientLight = calcAmbientLightEnd(albedo, blockAmbient);
    }

    // ambient (indirect) specular
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    if (depth < 1.0) {
        vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);
        vec3 viewDir = normalize(-worldPos);
        float roughness = pbrRoughness(float(data16.r >> 8) / 255.0);
        vec3 f0 = mix(DEFAULT_F0, toLinear(data.rgb), metalness);

        vec3 skyColor = vec3(0.0);
        float skyForSpec = 0.0;
        if (isOverworld(FogSkyBlend.g)) {
            skyColor = v_scatterColor;
            skyForSpec = skyLightmap;
        }
        ambientLight += calcAmbientSpecular(
            f0, roughness, normal, viewDir,
            skyColor, clamp(blockAmbient, 0.0, 1.0), skyForSpec, vanillaAO
        );
    }

#if DEBUG_DIMENSION_TINT
    if (isNetherworld(FogSkyBlend.g)) ambientLight += vec3(0.4, 0.0, 0.0);
    else if (isEndworld(FogSkyBlend.g)) ambientLight += vec3(0.4, 0.0, 0.4);
#endif

    fragData0 = vec4(0.0);
    fragData1 = vec4(ambientLight, 1.0);
    fragData2 = vec4(0.0);
}
#endif //DISCRETE_INDIRECT_COMBINED_LIGHTING_PASS

// Final scene color: lit surfaces + sky, with distance fog.
#if SURFACE_RADIANCE_UPSCALE_PASS
uniform vec4 FogColor;
uniform vec4 FogAndDistanceControl;
uniform vec4 CameraIsUnderwater;   // camera state from the engine (same as Mirai); used by isUnderwaterFog()
#define UW_CAMERA_UNIFORM 1
#define WATER_EYE_UNIFORM 1
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 SubPixelOffset;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_WaterDepth);
SAMPLER2D(s_DiffuseLighting);
SAMPLER2D(s_SpecularLighting);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);
uniform vec4 FogSkyBlend;

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/lighting.glsl"
#include "lib/fog.glsl"
#include "lib/materials.glsl"
#include "lib/ssr.glsl"
#include "lib/volumetric_rays.glsl"
#include "lib/clouds.glsl"
#include "lib/water_light.glsl"

layout(location = 2) flat in vec3 v_absorbColor;   // colour of the light, computed once per vertex
layout(location = 3) in vec2 v_projPos;
layout(location = 0) in vec2 v_texcoord0;
out vec4 fragData0;

bool waterBodyAt(vec2 uv) {
    return texture(s_SpecularLighting, uv).r < 1.0;
}

bool waterBodyNear(vec2 uv) {
    vec2 px = 1.5 / vec2(textureSize(s_SpecularLighting, 0));
    return waterBodyAt(uv) || waterBodyAt(uv + vec2(px.x, 0.0)) || waterBodyAt(uv - vec2(px.x, 0.0))
        || waterBodyAt(uv + vec2(0.0, px.y)) || waterBodyAt(uv - vec2(0.0, px.y));
}

void main() {
    bool uwCam = isUnderwaterFog();
    vec2 uv = v_texcoord0;
    float depth = sampleDepth(s_SceneDepth, uv);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);
    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    bool hasGeo = depth < 1.0;

    // kamera di air: piksel di luar badan air = udara (terlihat lewat permukaan)
    bool uwAir = uwCam && (hasGeo ? !waterBodyNear(uv) : worldPos.y > 0.0);
    bool uwWater = uwCam && !uwAir;

    // kamera di luar: piksel yang punya permukaan air di depannya
    float wdepth = sampleDepth(s_WaterDepth, uv);
    bool surf = !uwCam && waterDepthValid(wdepth, depth);
    vec3 surfPos = surf ? projToWorld(vec3(v_projPos, wdepth), u_invViewProj) : vec3(0.0);

    g_airOnly = !uwWater;
    initAtmosphere();

    vec3 outColor = vec3(0.0);
    if (hasGeo) {
        outColor = max(san(textureLod(s_DiffuseLighting, uv, 0.0).rgb), vec3(0.0));
        if (uwWater || (surf && waterBodyAt(uv))) {
            vec3 n = octToNdirSnorm(texture(s_Normal, uv).rg);
            if (surf) n = vec3(0.0, 1.0, 0.0);   // texel ini menyimpan normal permukaan air
            outColor = waterApplyCaustic(outColor, worldPos, n);
        }
    }

    float airDist = dist;
    if (uwWater) {
        outColor = hasGeo ? waterFog(outColor, dist) : waterFogColor();
    } else if (surf) {
        airDist = length(surfPos);
        outColor = hasGeo ? waterFog(outColor, max(dist - airDist, 0.0)) : waterFogColor();
        outColor = applyAerial(outColor, viewDir, airDist);
    } else if (hasGeo) {
        outColor = applyAerial(outColor, viewDir, dist);
    } else {
        outColor = calcSkyOrFogColor(viewDir);
    }

#if CLOUD_ENABLED
    // permukaan air menutup awan: hanya piksel udara
    if (isOverworld(FogSkyBlend.g) && !uwWater && !surf) {
        outColor = applyClouds(outColor, vec3(0.0), viewDir, hasGeo ? dist : 1e6,
            gl_FragCoord.xy, SubPixelOffset.xy, CLOUD_STEPS, CLOUD_LSTEPS);
    }
#endif

    if (isOverworld(FogSkyBlend.g)) {
        if (uwWater) {
            outColor += waterRays(vec3(0.0), viewDir, hasGeo ? dist : WATER_RAY_MAX,
                gl_FragCoord.xy, SubPixelOffset);
        } else if (surf) {
            outColor += waterRays(surfPos, viewDir, hasGeo ? max(dist - airDist, 0.0) : WATER_RAY_MAX,
                gl_FragCoord.xy, SubPixelOffset);
        }
#if VOL_ENABLED
        if (!uwCam) {
            float cloudVis = 1.0;
#if CLOUD_ENABLED
            if (!surf) cloudVis = mix(VOL_CLOUD_VIEW_MIN, 1.0, gCloudViewT);
#endif
            float len = surf ? airDist : (hasGeo ? dist : VOL_MAX_DIST);
            outColor += volSceneRays(viewDir, len, (surf || hasGeo) ? len : 1e6, v_absorbColor, cloudVis,
                gl_FragCoord.xy, SubPixelOffset);
        }
#endif
    }

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
    fragData0 = vec4(san(outColor), 1.0);
}
#endif //SURFACE_RADIANCE_UPSCALE_PASS
#endif //SHADER_STAGE__FRAGMENT
