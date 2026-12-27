#include "lib/bgfx_uniforms.glsl"
#include "lib/taau_utils.glsl"
#include "lib/gbuffer_utils.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
uniform vec4 SubPixelOffset;
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

#if TRANSPILE_TARGET__MSL
in float a_texcoord4;
#else
in int a_texcoord4;
#endif
in vec4 a_color0;
in vec4 a_normal;
in vec4 a_tangent;
in vec3 a_position;
in vec2 a_texcoord0;
in vec2 a_texcoord1;
#if INSTANCING__ON
in vec4 i_data1;
in vec4 i_data2;
in vec4 i_data3;
#endif

#if FORWARD_PBR_ALPHA_TEST_PASS || FORWARD_PBR_OPAQUE_PASS || FORWARD_PBR_TRANSPARENT_PASS
layout(location = 0) flat out vec3 v_absorbColor;
layout(location = 1) flat out vec3 v_scatterColor;
layout(location = 2) flat out int v_pbrTextureId;
layout(location = 3) out vec4 v_color0;
layout(location = 4) out vec3 v_tangent;
layout(location = 5) out vec3 v_bitangent;
layout(location = 6) out vec3 v_normal;
layout(location = 7) out vec3 v_worldPos;
layout(location = 8) out vec3 v_lightColor;
layout(location = 10) out vec2 v_lightmapUV;
layout(location = 11) out vec2 v_texcoord0;
#endif

void main() {
#if INSTANCING__ON
    vec3 worldPos = (instanceMatrix(i_data1, i_data2, i_data3) * vec4(a_position, 1.0)).xyz;
#else
    vec3 worldPos = (u_model[0] * vec4(a_position, 1.0)).xyz;
#endif

#if DEPTH_ONLY_ALPHA_TEST_PASS || DEPTH_ONLY_OPAQUE_PASS
#if RENDER_AS_BILLBOARDS__ON
    worldPos = applyBillboard(worldPos + 0.5, a_color0.rgb);
#endif
    gl_Position = u_viewProj * vec4(worldPos, 1.0);
#else
    v_pbrTextureId = int(a_texcoord4) & 0xFFFF;
    v_texcoord0 = unpackTexcoord0(a_texcoord0);

    Texcoord1Data data = unpackTexcoord1(a_texcoord1);
    v_lightColor = data.lightData * (a_normal.w * 0.5 + 0.5);
    v_lightmapUV = data.lightmapUV;
    v_normal = (u_model[0] * vec4(a_normal.xyz, 0.0)).xyz;
    v_tangent = (u_model[0] * vec4(a_tangent.xyz, 0.0)).xyz;
    v_bitangent = (u_model[0] * vec4(cross(a_normal.xyz, a_tangent.xyz) * a_tangent.w, 0.0)).xyz;
    v_worldPos = worldPos;
    v_color0 = a_color0;

    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
    v_absorbColor = absorbColor;
    v_scatterColor = scatterColor;

    gl_Position = jitterVertexPosition(SubPixelOffset, worldPos, u_view, u_proj);
#endif
}
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#if DEPTH_ONLY_ALPHA_TEST_PASS || DEPTH_ONLY_OPAQUE_PASS
out vec4 fragData0;
void main() {
    fragData0 = vec4(0.0);
}
#else
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 AmbientLightParams;
uniform vec4 FogSkyBlend;
uniform vec4 FogAndDistanceControl;
uniform vec4 RenderChunkFogAlpha;
uniform vec4 FogColor;
uniform vec4 SunColor;
uniform vec4 SunDir;
uniform vec4 MoonDir;

SAMPLER2D(s_MatTexture);
SAMPLER2D(s_PreviousFrameAverageLuminance);

#define ATMOS_TEXTURE 1
#include "lib/materials.glsl"
#include "lib/forward_shading.glsl"
#include "lib/sky_view.glsl"
#include "lib/clouds.glsl"
uniform vec4 SubPixelOffset;
uniform vec4 CameraLightIntensity;
#include "lib/ground_fog.glsl"

#define GLASS_REFL_STRENGTH 0.5   // kekuatan pantulan langit di kaca (0 = mati)
#define GLASS_REFL_MAX 0.25       // batas di sudut landai
#define GLASS_ROUGHNESS 0.05   // translucent blocks are at least this smooth

layout(location = 0) flat in vec3 v_absorbColor;
layout(location = 1) flat in vec3 v_scatterColor;
layout(location = 2) flat in int v_pbrTextureId;
layout(location = 3) in vec4 v_color0;
layout(location = 4) in vec3 v_tangent;
layout(location = 5) in vec3 v_bitangent;
layout(location = 6) in vec3 v_normal;
layout(location = 7) in vec3 v_worldPos;
layout(location = 8) in vec3 v_lightColor;
layout(location = 10) in vec2 v_lightmapUV;
layout(location = 11) in vec2 v_texcoord0;

out vec4 fragData0;

void main() {
    vec3 fNormal = gl_FrontFacing ? -v_normal : v_normal;
    fNormal = normalize(fNormal);

    vec3 normal = fNormal;
    vec4 mers = vec4(0.0, 0.0, 1.0, 0.0);
    texturePBRMaterials(
        s_MatTexture,
        v_pbrTextureId,
        v_texcoord0,
        v_tangent,
        v_bitangent,
        normal,
        mers
    );

    vec4 albedo = texture(s_MatTexture, v_texcoord0);

    vec3 nColor = normalize(v_color0.rgb);
    float nColorAvg = colorAvg(nColor);
    float vanillaAO = colorAvg(v_color0.rgb);
    if (any(notEqual(nColor.ggb, nColor.brr))) {
        albedo.rgb *= nColor;
        vanillaAO /= nColorAvg;
    }
    albedo.rgb = toLinear(albedo.rgb);

    vec3 f0 = mix(GLASS_F0, albedo.rgb, mers.r);

    vec3 alwaysLit = albedo.rgb * mers.g * EMISSIVE_MATERIAL_INTENSITY;

    vec3 outColor = applyForwardShading(
        mers,
        f0,
        vec4(albedo.rgb, vanillaAO),
        v_worldPos,
        normal,
        v_lightColor,
        alwaysLit,
        v_scatterColor,
        v_absorbColor,
        v_lightmapUV
    );

    float alpha = albedo.a;

    // glass and other translucent blocks reflect the sky and the clouds
    float skyVisible = isOverworld(FogSkyBlend.g) ? smoothstep(0.93, 0.99, v_lightmapUV.g) : 0.0;   // fix 247: pantulan langit tidak bocor ke dalam ruangan
    if (alpha < 0.99 && skyVisible > 0.0 && !isUnderwaterFog()) {
        vec3 viewDir = normalize(v_worldPos);
        vec3 n = dot(normal, viewDir) > 0.0 ? -normal : normal;
        vec3 R = reflect(viewDir, n);
        float F = clamp01(envBRDFApprox(GLASS_F0, min(mers.b, GLASS_ROUGHNESS),
            max(dot(n, -viewDir), 1e-3)).g) * skyVisible;
        F = min(F * GLASS_REFL_STRENGTH, GLASS_REFL_MAX);   // fix 248
        vec3 refl = calcAerialColor(R);
#if CLOUD_ENABLED
        refl = applyClouds(refl, v_worldPos, R, 1e6, gl_FragCoord.xy, vec2(0.0),
            CLOUD_REFL_STEPS, CLOUD_REFL_LSTEPS);
#endif
        float newAlpha = mix(alpha, 1.0, F);
        outColor = (outColor * alpha * (1.0 - F) + refl * F) / max(newAlpha, EPS_4);
        alpha = newAlpha;
    }

#if GFOG_ENABLED
    // fix 258: kaca / blok tembus pandang ikut ground fog yang sama dengan medan
    if (isOverworld(FogSkyBlend.g) && !isUnderwaterFog())
        outColor = groundFog(outColor, normalize(v_worldPos), length(v_worldPos), 1.0, gl_FragCoord.xy);
#endif

    outColor = preExposeLighting(outColor, texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);

    fragData0 = vec4(outColor, alpha);
}
#endif
#endif //SHADER_STAGE__FRAGMENT
