#include "lib/bgfx_uniforms.glsl"
#include "lib/taau_utils.glsl"
#include "lib/gbuffer_utils.glsl"

// POM runs only on the opaque prepass: alpha tested geometry (plants, leaves, crossed quads) has no
// block aligned tile frame and its cut-outs would show the neighbouring tile ("tile lines").
#ifndef POM_ENABLED
#define POM_ENABLED 1
#endif
#if POM_ENABLED && GEOMETRY_PREPASS_PASS && !GEOMETRY_PREPASS_ALPHA_TEST_PASS && !defined(MATERIAL_RENDERCHUNK_PREPASS_BILLBOARD)
#define POM_ACTIVE 1
#else
#define POM_ACTIVE 0
#endif

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
uniform vec4 SubPixelOffset;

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

#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS
layout(location = 0) flat out int v_pbrTextureId;
layout(location = 1) out vec4 v_color0;
layout(location = 2) out vec3 v_tangent;
layout(location = 3) out vec3 v_bitangent;
layout(location = 4) out vec3 v_normal;
layout(location = 5) out vec3 v_worldPos;
layout(location = 6) out vec3 v_lightColor;
layout(location = 7) out vec2 v_lightmapUV;
#if SEASONS__OFF
layout(location = 8) out vec2 v_ditheringAndMaskTinting;
#endif
#if POM_ACTIVE
layout(location = 10) out vec3 v_blockPos;   // chunk-local block position (POM tile frame)
layout(location = 11) out float v_partialFace; // 1 = face does not cover whole blocks (no POM)
#endif
#endif
#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS || DEPTH_ONLY_ALPHA_TEST_PASS
layout(location = 9) out vec2 v_texcoord0;
#endif

void main() {
#if INSTANCING__ON
    vec3 worldPos = (instanceMatrix(i_data1, i_data2, i_data3) * vec4(a_position, 1.0)).xyz;
#else
    vec3 worldPos = (u_model[0] * vec4(a_position, 1.0)).xyz;
#endif

#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS || DEPTH_ONLY_ALPHA_TEST_PASS
    v_texcoord0 = unpackTexcoord0(a_texcoord0);
#endif

#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS
#ifdef MATERIAL_RENDERCHUNK_PREPASS_BILLBOARD
    vec4 color = vec4(1.0);
    worldPos = applyBillboard(worldPos + 0.5, a_color0.rgb);
#else
    vec4 color = a_color0;
#endif

    Texcoord1Data data = unpackTexcoord1(a_texcoord1);
#if SEASONS__OFF
    v_ditheringAndMaskTinting = data.ditheringAndMaskTinting;
#endif
    v_lightColor = data.lightData * (a_normal.w * 0.5 + 0.5);
    v_lightmapUV = data.lightmapUV;
    v_pbrTextureId = int(a_texcoord4) & 0xFFFF;
    v_worldPos = worldPos;
#if POM_ACTIVE
    v_blockPos = a_position;
    {
        // in-plane vertex coordinates that are not on the block grid -> partial face
        vec3 an = abs(a_normal.xyz);
        vec3 axis = vec3(step(max(an.y, an.z), an.x), step(max(an.x, an.z), an.y),
            step(max(an.x, an.y), an.z));
        vec3 fr = abs(a_position - floor(a_position + 0.5)) * (vec3(1.0) - axis);
        // plants / crops are NOT block faces: crossed quads are tilted, crop quads are axis aligned but sit off the grid (0.25 / 0.75)
        float offPlane = dot(abs(a_position - floor(a_position + 0.5)), axis);
        bool tilted = max(an.x, max(an.y, an.z)) < 0.99;
        bool offGridWall = an.y < 0.5 && offPlane > 0.01;
        v_partialFace = (max(fr.x, max(fr.y, fr.z)) > 0.01 || tilted || offGridWall) ? 1.0 : 0.0;
    }
#endif
    v_color0 = color;
    v_normal = (u_model[0] * vec4(a_normal.xyz, 0.0)).xyz;
    v_tangent = (u_model[0] * vec4(a_tangent.xyz, 0.0)).xyz;
    v_bitangent = (u_model[0] * vec4(cross(a_normal.xyz, a_tangent.xyz) * a_tangent.w, 0.0)).xyz;

    gl_Position = jitterVertexPosition(SubPixelOffset, worldPos, u_view, u_proj);
#else
    gl_Position = u_viewProj * vec4(worldPos, 1.0);
#endif
}
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
SAMPLER2D(s_MatTexture);

#if DEPTH_ONLY_ALPHA_TEST_PASS
layout(location = 9) in vec2 v_texcoord0;
out vec4 fragColor;
void main() {
    if (texture(s_MatTexture, v_texcoord0).a < 0.5) discard;
    fragColor = vec4(0.0);
}
#endif //DEPTH_ONLY_ALPHA_TEST_PASS

#if DEPTH_ONLY_OPAQUE_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(1.0);
}
#endif //DEPTH_ONLY_OPAQUE_PASS

#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS

uniform vec4 SubPixelOffset;
uniform vec4 LightWorldSpaceDirection;   // light axis of the prepass (sun or moon); used by the POM self shadow
SAMPLER2D(s_SeasonsTexture);

#include "lib/common.glsl"
#include "lib/materials.glsl"

layout(location = 0) flat in int v_pbrTextureId;
layout(location = 1) in vec4 v_color0;
layout(location = 2) in vec3 v_tangent;
layout(location = 3) in vec3 v_bitangent;
layout(location = 4) in vec3 v_normal;
layout(location = 5) in vec3 v_worldPos;
layout(location = 6) in vec3 v_lightColor;
layout(location = 7) in vec2 v_lightmapUV;
layout(location = 9) in vec2 v_texcoord0;
#if POM_ACTIVE
layout(location = 10) in vec3 v_blockPos;
layout(location = 11) in float v_partialFace;
#endif
#if SEASONS__OFF
layout(location = 8) in vec2 v_ditheringAndMaskTinting;
#endif

layout(location = 0) out uvec4 fragData0;
layout(location = 1) out vec4 fragData1;
layout(location = 2) out vec4 fragData2;

void main() {
    vec3 fNormal = gl_FrontFacing ? -v_normal : v_normal;
    fNormal = normalize(fNormal);

    vec3 normal = fNormal;
    vec4 mers = vec4(0.0, 0.0, 1.0, 0.0);

    // Parallax occlusion mapping: moves the uv along the view ray inside the block's own tile.
    // The original uv derivatives are kept for texture filtering.
    vec2 uv = v_texcoord0;
    vec2 gradX = dFdx(v_texcoord0);
    vec2 gradY = dFdy(v_texcoord0);
    float pomCavity = 1.0;
    float pomShadow = 1.0;
    float pomSrc = 0.0;
#if POM_ACTIVE
    uv = pomParallax(
        s_MatTexture,
        v_pbrTextureId,
        v_texcoord0,
        v_worldPos,
        v_blockPos,
        fNormal,
        v_partialFace,
        gradX,
        gradY,
        pomNoise(gl_FragCoord.xy, SubPixelOffset),
        LightWorldSpaceDirection.xyz,
        pomShadow,
        pomCavity,
        pomSrc
    );
    // Cutout geometry (plants, crops, leaves, panes) has no tile frame: a shifted uv lands in the transparent part of the tile and the
    // whole plant is cut away. The unshifted texel decides (the sample is outside any branch, the derivatives stay uniform).
    if (texture(s_MatTexture, v_texcoord0).a < 0.999) {
        uv = v_texcoord0;
        pomCavity = 1.0;
        pomShadow = 1.0;
    }
#endif

    texturePBRMaterialsGrad(
        s_MatTexture,
        v_pbrTextureId,
        uv,
        gradX,
        gradY,
        v_tangent,
        v_bitangent,
        normal,
        mers
    );

#if POM_ACTIVE
    vec4 albedo = textureGrad(s_MatTexture, uv, gradX, gradY);
#else
    vec4 albedo = texture(s_MatTexture, v_texcoord0);   // exactly what Mirai does where POM is off (no explicit gradients)
#endif
    albedo.rgb *= mix(1.0, pomCavity, POM_ALBEDO_DARKEN);
#if POM_DEBUG_TILE && POM_ACTIVE
    albedo.rgb = vec3(fract(v_blockPos));   // gradient must restart at every block edge
#endif
#if POM_DEBUG_SOURCE && POM_ACTIVE
    {
        vec3 dc = vec3(0.0);
        if (pomSrc > 6.5) dc = vec3(0.0, 1.0, 1.0);
        else if (pomSrc > 5.5) dc = vec3(0.4);
        else if (pomSrc > 4.5) dc = vec3(1.0, 0.0, 0.0);
        else if (pomSrc > 3.5) dc = vec3(1.0, 0.0, 1.0);
        else if (pomSrc > 2.5) dc = vec3(1.0, 1.0, 0.0);
        else if (pomSrc > 1.5) dc = vec3(0.0, 0.3, 1.0);
        else if (pomSrc > 0.5) dc = vec3(0.0, 1.0, 0.0);
        albedo.rgb = dc * mix(0.4, 1.0, pomCavity);
    }
#endif
#if POM_DEBUG_HEIGHT && POM_ACTIVE
    albedo.rgb = vec3(pomCavity);           // rebuilt height: raised = bright, deep = dark
#endif

// DIAGNOSTIC (set back to 0 after the test):
//   1 = alpha tested pixels that would be cut away are painted MAGENTA instead. Look at the plant that is missing:
//       magenta rectangle there  -> the quad is drawn but its alpha is < 0.5 (alpha / texture sampling problem)
//       no magenta, nothing at all -> the quad never reaches this pass
#define PLANT_DEBUG 0
#if GEOMETRY_PREPASS_ALPHA_TEST_PASS
#if PLANT_DEBUG == 1
    if (albedo.a < 0.5) albedo = vec4(1.0, 0.0, 1.0, 1.0);
#else
    if (albedo.a < 0.5) discard;
#endif
#endif

#if SEASONS__ON
    float vanillaAO = v_color0.a;
    albedo.rgb *= mix(vec3(1.0), texture(s_SeasonsTexture, v_color0.rg).rgb * 2.0, v_color0.b);
#else
    float vanillaAO = colorAvg(v_color0.rgb);
    if (v_ditheringAndMaskTinting.y > 0.0) {
        albedo.rgb = mix(albedo.rgb, albedo.rgb * v_color0.rgb, albedo.a);
        vanillaAO = v_color0.a;
    } else {
        vec3 nColor = normalize(v_color0.rgb);
        float nColorAvg = colorAvg(nColor);
        if (any(notEqual(nColor.ggb, nColor.brr))) {
            albedo.rgb *= nColor;
            vanillaAO /= nColorAvg;
        }
    }
#endif

    // NaN / Inf guards: one bad texel or a degenerate tangent frame must not reach the G-buffer
    // (it shows up as bright coloured speckles after lighting and tone mapping)
    if (!(dot(normal, normal) > 1e-8)) normal = fNormal;
    normal = normalize(normal);
    if (!(dot(albedo.rgb, albedo.rgb) < 1e6)) albedo.rgb = vec3(0.0);
    if (!(dot(mers, mers) < 1e6)) mers = vec4(0.0, 0.0, 1.0, 0.0);
    if (!(vanillaAO < 1e3)) vanillaAO = 1.0;

    vanillaAO *= pomCavity;   // deep texels also get less ambient light

#if POM_ACTIVE && POM_SHADOW
    // POM self shadow: the lighting pass has no height data, so a shadowed texel gets a normal that is
    // turned away from the light: its direct light (Lambert + relief block) fades out, ambient stays.
    if (pomShadow < 0.999) {
        vec3 Ls = LightWorldSpaceDirection.xyz;
        float lsLen = length(Ls);
        if (lsLen > 0.5) {
            Ls /= lsLen;
            if (Ls.y < 0.0) Ls = -Ls;
            float c = max(dot(normal, Ls), 0.15);
            normal = normalize(normal - Ls * (c * (1.0 - pomShadow) * POM_SHADOW_NORMAL_TILT));
        }
    }
#endif

    uvec2 packedLight = packLight(swLightColor(v_lightColor, v_lightmapUV.r));

    fragData0 = uvec4(pack2x8(mers.bg), packedLight, pack2x8(vec2(vanillaAO, v_lightmapUV.y)));
    fragData1 = vec4(albedo.rgb, packMetalnessSubsurface(mers.r, mers.a));
    fragData2.xy = ndirToOctSnorm(normal);
    fragData2.zw = calculateMotionVector(
        v_worldPos,
        v_worldPos - u_prevWorldPosOffset.xyz,
        u_viewProj,
        u_prevViewProj
    );
}
#endif
#endif //SHADER_STAGE__FRAGMENT
