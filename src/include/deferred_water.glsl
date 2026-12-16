#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FALLBACK_PASS
void main() {
    gl_Position = vec4(0.0);
}
#else
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 0) flat out vec3 v_scatterColor;
layout(location = 1) flat out vec3 v_absorbColor;
layout(location = 2) out vec2 v_texcoord0;
layout(location = 3) out vec2 v_projPos;

void main() {
    v_texcoord0 = a_texcoord0;
    v_projPos = a_position.xy * 2.0 - 1.0;
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
    v_absorbColor = absorbColor;
    v_scatterColor = scatterColor;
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
#else
uniform vec4 FogColor;
uniform vec4 FogAndDistanceControl;
uniform vec4 RenderChunkFogAlpha;
uniform vec4 SunDir;
uniform vec4 SunColor;

SAMPLER2D(s_SceneDepth);
SAMPLER2D(s_PreviousFrameAverageLuminance);
SAMPLER2D(s_ColorMetalnessSubsurface);
SAMPLER2D(s_Normal);
USAMPLER2D(s_EmissiveAmbientLinearRoughness);
uniform vec4 FogSkyBlend;
uniform vec4 AmbientLightParams;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 MoonDir;

#include "lib/common.glsl"
#include "lib/space_transf.glsl"
#include "lib/fog.glsl"
#include "lib/materials.glsl"
#include "lib/ssr.glsl"
#include "lib/direct_light.glsl"
#include "lib/clouds.glsl"

// Flat water tint. Replace with your own water shading.
#define WATER_TINT vec3(0.02, 0.07, 0.14)
#define WATER_ALPHA 0.5

// ---- water BRDF (flat surface for now; roughness is what the waves will drive later) ----
#define WATER_ROUGHNESS 0.14          // perceptual roughness of the surface (lobe width of reflection + glint)
#define WATER_SUN_RADIUS 0.08         // angular radius of the sun / moon for the glint (round disc, not a needle)
#define WATER_GLINT_STRETCH 4.0       // how much longer than wide the glint becomes when the sun is low (and the view is grazing)
#define WATER_GLINT_STRETCH_ELEV 0.65 // sun height (sin of elevation) at and above which the glint is round
#define WATER_GLINT_KEEP 0.6          // 0 = longer glint gets dimmer, 1 = keeps its peak brightness
#define WATER_SPEC_MAX 14.0           // cap of the glint (HDR; the bloom takes the rest)
#define WATER_SPEC_INTENSITY 1.0

layout(location = 0) flat in vec3 v_scatterColor;
layout(location = 1) flat in vec3 v_absorbColor;
layout(location = 2) in vec2 v_texcoord0;
layout(location = 3) in vec2 v_projPos;

out vec4 fragColor;

// This pass has no lit scene colour, so the reflected block is lit again from the G-buffer
// (albedo, normal, lightmap, sun shadow map), the same data plain36 unpacks. No point lights.
vec3 shadeHit(vec2 uv, vec3 fallback) {
    vec4 data = texelFetch(s_ColorMetalnessSubsurface,
        ivec2(uv * vec2(textureSize(s_ColorMetalnessSubsurface, 0))), 0);
    if (dot(data.rgb, data.rgb) < 1e-5) return fallback;

    uvec4 data16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
        uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
    float skyLight = float(data16.a & 0xFFu) / 255.0;
    vec3 blockLight = vec3(data16.g >> 8, data16.g & 0xFFu, data16.b >> 8) / 255.0
        * (float(data16.b & 0xFFu) / 255.0);
    float emissive = float(data16.r & 0xFFu) / 255.0;

    vec3 albedo = toLinear(data.rgb) * (1.0 - unpackMetalness(data.a));
    vec3 n = octToNdirSnorm(texelFetch(s_Normal,
        ivec2(uv * vec2(textureSize(s_Normal, 0))), 0).rg);
    vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;

    // position of the reflected surface, for the shadow map
    vec3 ndc = vec3(uv * 2.0 - 1.0, sampleDepth(s_SceneDepth, uv));
#if !TRANSPILE_TARGET__GLSL
    ndc.y = -ndc.y;
#endif
    vec3 hitPos = projToWorld(ndc, u_invViewProj);

    float NdL = clamp01(dot(n, lightDir));
    float shadow = NdL > 0.0 ? calcDirectionalShadow(hitPos, n, lightDir, skyLight) : 0.0;

    vec3 sun = v_absorbColor * NdL * shadow;
    vec3 sky = v_scatterColor * skyLight * skyLight * mix(0.55, 1.0, n.y * 0.5 + 0.5);
    return albedo * (sun + sky + blockLight + emissive * EMISSIVE_MATERIAL_INTENSITY);
}

void main() {
    float depth = sampleDepth(s_SceneDepth, v_texcoord0);
    vec3 worldPos = projToWorld(vec3(v_projPos, depth), u_invViewProj);

    float dist = length(worldPos);
    vec3 viewDir = worldPos / max(dist, EPS_4);
    initAtmosphere();

    vec3 outColor = WATER_TINT * luminance(v_absorbColor * 0.2 + v_scatterColor);
    float alpha = WATER_ALPHA;

    vec3 sunSpec = vec3(0.0);

    if (!isUnderwaterFog()) {
        vec3 normal = octToNdirSnorm(texture(s_Normal, v_texcoord0).rg);
        if (dot(normal, viewDir) > 0.0) normal = -normal;
        vec3 R = reflect(viewDir, normal);
        float nDotV = max(dot(normal, -viewDir), 1e-3);

        // Reflection weight: split-sum environment BRDF (Fresnel x roughness x geometry) instead of
        // plain Schlick, so the reflection of the sky / scene follows the same BRDF as the sun glint.
        float fresnel = clamp01(envBRDFApprox(WATER_F0, WATER_ROUGHNESS, nDotV).g);

        // sky for rays that hit nothing, only where the water itself is open to the sky
        uvec4 water16 = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(
            v_texcoord0 * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0) & 0xFFFFu;
        float skyLight = float(water16.a & 0xFFu) / 255.0;
        float skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(0.5, 1.0, skyLight) : 0.0;
        vec3 skyRefl = calcAerialColor(R);
#if CLOUD_ENABLED
        if (skyVisible > 0.0) {
            skyRefl = applyClouds(skyRefl, worldPos, R, 1e6, gl_FragCoord.xy, vec2(0.0),
                CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
        }
#endif
        vec3 reflection = mix(outColor, skyRefl, skyVisible);

        vec2 hitUv;
        float hitDist;
        float confidence = traceSSR(s_SceneDepth, s_Normal,
            worldPos + normal * (0.02 + dist * 0.002), R, hitUv, hitDist);
        if (confidence > 0.0) {
            vec3 hitColor = shadeHit(hitUv, reflection);
            hitColor = applyAerial(hitColor, R, hitDist);
            reflection = mix(reflection, hitColor, confidence);
        }

        outColor = mix(outColor, reflection, fresnel);
        alpha = mix(WATER_ALPHA, 1.0, fresnel);

        // Direct sun / moon: Cook-Torrance with a stretched GGX lobe + the real shadow map.
        vec3 lightDir = DirectionalLightSourceWorldSpaceDirection.xyz;
        float lightLen = length(lightDir);
        if (lightLen > 0.5) {
            lightDir /= lightLen;
            float lightUp = smoothstep(0.0, 0.06, lightDir.y);
            if (lightUp > 0.0 && skyLight > 0.0) {
                float shadow = calcDirectionalShadow(worldPos, normal, lightDir, skyLight);
                // low sun -> long glint (not a small one): the stretch grows as the sun goes down
                float lowSun = pow(1.0 - clamp01(lightDir.y / WATER_GLINT_STRETCH_ELEV), 1.5);
                // only where the view is grazing: looking steeply down at the water the glint stays round, so the
                // streak does not run all the way to your feet
                float graze = 1.0 - smoothstep(0.2, 0.7, nDotV);
                float stretch = 1.0 + (WATER_GLINT_STRETCH - 1.0) * lowSun * graze;
                sunSpec = v_absorbColor * shadow * lightUp * WATER_SPEC_INTENSITY
                    * specularGGXStretched(normal, -viewDir, lightDir, WATER_ROUGHNESS, WATER_F0,
                        stretch, WATER_SUN_RADIUS, WATER_GLINT_KEEP, WATER_SPEC_MAX);
            }
        }
    }

    // The glint is added on top of the alpha blended water: raise the alpha where it is bright and
    // divide, so the blend does not dim it by the water transparency.
    float specAlpha = clamp01(luminance(sunSpec) * 0.5);
    float alphaFinal = mix(alpha, 1.0, specAlpha);
    outColor = (outColor * alpha + sunSpec) / max(alphaFinal, EPS_4);
    alpha = alphaFinal;

    outColor = applyAerialFog(outColor, worldPos);

    outColor = preExposeLighting(outColor,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

    if (!(dot(outColor, outColor) < 1e8)) outColor = vec3(0.0);   // NaN / Inf guard
    fragColor = vec4(outColor, alpha);
}
#endif
#endif //SHADER_STAGE__FRAGMENT
