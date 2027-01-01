#include "lib/bgfx_uniforms.glsl"
#include "lib/taau_utils.glsl"
#include "lib/gbuffer_utils.glsl"
#include "lib/common.glsl"

// 1 = normal always faces the camera (crossed plants / double sided quads), 0 = gl_FrontFacing as before
#define NORMAL_FLIP_MODE 1
// 1 = alpha tested geometry: red = gl_FrontFacing true, green = false (are the "invisible" plant planes drawn at all?)
#define ALPHA_FACING_DEBUG 0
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
#endif
#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS || DEPTH_ONLY_ALPHA_TEST_PASS
layout(location = 9) out vec2 v_texcoord0;
#endif
#if DEPTH_ONLY_ALPHA_TEST_PASS || DEPTH_ONLY_OPAQUE_PASS
// RSM: warna ikut ditulis ke shadow map
layout(location = 1) out vec4 v_color0;
#if !SEASONS__ON   // pass depth tidak selalu diberi define SEASONS__*
layout(location = 8) out vec2 v_ditheringAndMaskTinting;
#endif
#if DEPTH_ONLY_OPAQUE_PASS
layout(location = 9) out vec2 v_texcoord0;
#endif
layout(location = 10) flat out float v_rsmShadow;   // 1 = proyeksi ortografis (shadow map)
#endif

void main() {
#if INSTANCING__ON
    vec3 worldPos = (instanceMatrix(i_data1, i_data2, i_data3) * vec4(a_position, 1.0)).xyz;
#else
    vec3 worldPos = (u_model[0] * vec4(a_position, 1.0)).xyz;
#endif

    v_texcoord0 = unpackTexcoord0(a_texcoord0);
#if DEPTH_ONLY_ALPHA_TEST_PASS || DEPTH_ONLY_OPAQUE_PASS
#ifdef MATERIAL_RENDERCHUNK_PREPASS_BILLBOARD
    v_color0 = vec4(1.0);
#else
    v_color0 = a_color0;
#endif
#if !SEASONS__ON
    v_ditheringAndMaskTinting = unpackTexcoord1(a_texcoord1).ditheringAndMaskTinting;
#endif
    v_rsmShadow = abs(u_viewProj[0][3]) + abs(u_viewProj[1][3]) + abs(u_viewProj[2][3]) < 1e-6 ? 1.0 : 0.0;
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

#if DEPTH_ONLY_ALPHA_TEST_PASS || DEPTH_ONLY_OPAQUE_PASS
#include "lib/rsm_code.glsl"
SAMPLER2D(s_SeasonsTexture);
layout(location = 1) in vec4 v_color0;
#if !SEASONS__ON
layout(location = 8) in vec2 v_ditheringAndMaskTinting;
#endif
layout(location = 9) in vec2 v_texcoord0;
layout(location = 10) flat in float v_rsmShadow;
out vec4 fragColor;

// warna (gamma) dengan tint bioma, aturan yang sama dengan geometry prepass
vec3 rsmCasterColor(vec4 tex) {
    vec3 c = tex.rgb;
#if SEASONS__ON
    vec3 season = texture(s_SeasonsTexture, v_color0.rg).rgb;
    if (dot(season, vec3(1.0)) > 0.01) c *= mix(vec3(1.0), season * 2.0, v_color0.b);
#else
    if (v_ditheringAndMaskTinting.y > 0.0) {
        c = mix(c, c * v_color0.rgb, tex.a);
    } else {
        vec3 n = v_color0.rgb / max(length(v_color0.rgb), 1e-4);
        if (any(notEqual(n.ggb, n.brr))) c *= n;
    }
#endif
    return c;
}

void main() {
    vec4 tex = texture(s_MatTexture, v_texcoord0);
#if DEPTH_ONLY_ALPHA_TEST_PASS
    if (tex.a < 0.5) discard;
    fragColor = vec4(0.0);
#else
    fragColor = vec4(1.0);
#endif
    gl_FragDepth = v_rsmShadow > 0.5
        ? rsmEncodeDepth(gl_FragCoord.z, rsmCasterColor(tex), ivec2(gl_FragCoord.xy))
        : gl_FragCoord.z;
}
#endif //DEPTH_ONLY_ALPHA_TEST_PASS || DEPTH_ONLY_OPAQUE_PASS

#if GEOMETRY_PREPASS_PASS || GEOMETRY_PREPASS_ALPHA_TEST_PASS

uniform vec4 SubPixelOffset;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;   // the real sun / moon axis (declared in the material json too)
uniform vec4 LightWorldSpaceDirection;
SAMPLER2D(s_SeasonsTexture);

#include "lib/common.glsl"
#include "lib/materials.glsl"
#define RAIN_RIPPLE_TEXTURE 1
#include "lib/rain_wet.glsl"


layout(location = 0) flat in int v_pbrTextureId;
layout(location = 1) in vec4 v_color0;
layout(location = 2) in vec3 v_tangent;
layout(location = 3) in vec3 v_bitangent;
layout(location = 4) in vec3 v_normal;
layout(location = 5) in vec3 v_worldPos;
layout(location = 6) in vec3 v_lightColor;
layout(location = 7) in vec2 v_lightmapUV;
layout(location = 9) in vec2 v_texcoord0;
#if SEASONS__OFF
layout(location = 8) in vec2 v_ditheringAndMaskTinting;
#endif

layout(location = 0) out uvec4 fragData0;
layout(location = 1) out vec4 fragData1;
layout(location = 2) out vec4 fragData2;

void main() {
#if NORMAL_FLIP_MODE == 1
    // always face the camera, whatever gl_FrontFacing means on this GPU / API (Y flip, two sided plants)
    vec3 fNormal = normalize(v_normal);
    if (dot(fNormal, -v_worldPos) < 0.0) fNormal = -fNormal;
#else
    vec3 fNormal = gl_FrontFacing ? -v_normal : v_normal;
    fNormal = normalize(fNormal);
#endif

    vec3 normal = fNormal;
    vec4 mers = vec4(0.0, 0.0, 1.0, 0.0);

    vec2 uv = v_texcoord0;
    vec2 gradX = dFdx(v_texcoord0);
    vec2 gradY = dFdy(v_texcoord0);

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

    vec4 albedo = textureGrad(s_MatTexture, uv, gradX, gradY);
    // fix 245: rail = bidang datar setinggi 1/16 blok. Alpha & warna dari mip 0, sebab mip jauh
    // merata-ratakan lubang jadi solid. Karpet juga 1/16 tetapi opak penuh, jadi tidak terpotong.
    bool flatRail = fNormal.y > 0.99 && abs(fract(v_worldPos.y - WorldOrigin.y) - 0.0625) < RAIL_Y_TOL;
    if (flatRail) {
        albedo = textureLod(s_MatTexture, uv, 0.0);
        if (albedo.a < 0.5) discard;
    }
#if GEOMETRY_PREPASS_ALPHA_TEST_PASS
    if (albedo.a < 0.5) discard;
    if (mers.r < 0.01) mers.a = max(mers.a, FOLIAGE_SUBSURFACE);   // daun / tanaman: subsurface terus
#if ALPHA_FACING_DEBUG
    albedo.rgb = gl_FrontFacing ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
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
    // fix 201: logam = kekasaran dibatasi, supaya SSR tidak hanya muncul di texel tertentu (0.0 .. 1.0; 1.0 = seperti dulu)
    mers.b = mix(mers.b, min(mers.b, METAL_ROUGH_MAX), smoothstep(0.5, 0.9, mers.r));
    if (!(vanillaAO < 1e3)) vanillaAO = 1.0;
#if GEOMETRY_PREPASS_ALPHA_TEST_PASS
    // fix 245: rail bukan daun; texel abu-abu = logam, kayu bantalan (cokelat) tetap bukan logam
    if (flatRail) {
        float hi = max(albedo.r, max(albedo.g, albedo.b));
        float lo = min(albedo.r, min(albedo.g, albedo.b));
        bool steel = hi > 0.2 && (hi - lo) < hi * RAIL_GREY_SAT;
        mers.r = steel ? 1.0 : 0.0;
        mers.b = steel ? RAIL_METAL_ROUGH : max(mers.b, 0.85);
        mers.a = 0.0;
    }
#endif
#if RAIL_DEBUG
    if (flatRail) {
#if GEOMETRY_PREPASS_ALPHA_TEST_PASS
        albedo.rgb = vec3(1.0, 0.0, 1.0);   // magenta = pass alpha test
#else
        albedo.rgb = vec3(0.0, 1.0, 1.0);   // cyan = pass opak
#endif
    }
#endif

    // fix 220: hujan (roughness genangan masuk G-buffer)
    applyRainPrepass(albedo.rgb, normal, mers.b, unpackMetalness(packMetalnessSubsurface(mers.r, mers.a)),
        mers.a > 0.5, v_lightmapUV.y, fNormal, v_worldPos);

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
