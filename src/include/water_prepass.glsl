#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#include "lib/gbuffer_utils.glsl"

in vec2 a_texcoord1;
in vec4 a_normal;
in vec4 a_tangent;
in vec3 a_position;
in vec2 a_texcoord0;
#if INSTANCING__ON
in vec4 i_data1;
in vec4 i_data2;
in vec4 i_data3;
#endif

#if !DEPTH_ONLY_ALPHA_TEST_PASS
layout(location = 0) out vec3 v_normal;
layout(location = 1) out vec3 v_worldPos;
#if DEPTH_AND_NORMAL_PASS
#else
layout(location = 2) out vec3 v_tangent;
layout(location = 3) out vec3 v_bitangent;
layout(location = 4) out vec3 v_lightColor;
layout(location = 5) out vec2 v_lightmapUV;
#endif
#endif

void main() {
#if INSTANCING__ON
    vec3 worldPos = (instanceMatrix(i_data1, i_data2, i_data3) * vec4(a_position, 1.0)).xyz;
#else
    vec3 worldPos = (u_model[0] * vec4(a_position, 1.0)).xyz;
#endif
    vec4 clipPos = u_viewProj * vec4(worldPos, 1.0);

#if !DEPTH_ONLY_ALPHA_TEST_PASS
    v_worldPos = worldPos;
    v_normal = (u_model[0] * vec4(a_normal.xyz, 0.0)).xyz;
#if DEPTH_AND_NORMAL_PASS
#else
    Texcoord1Data data = unpackTexcoord1(a_texcoord1);
    v_lightColor = data.lightData * (a_normal.w * 0.5 + 0.5);
    v_lightmapUV = data.lightmapUV;
    v_tangent = (u_model[0] * vec4(a_tangent.xyz, 0.0)).xyz;
    v_bitangent = (u_model[0] * vec4(cross(a_normal.xyz, a_tangent.xyz) * a_tangent.w, 0.0)).xyz;
#endif
#endif

    gl_Position = clipPos;
}
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#if DEPTH_ONLY_ALPHA_TEST_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(1.0);
}
#endif //DEPTH_ONLY_ALPHA_TEST_PASS

#if DEPTH_AND_NORMAL_PASS
layout(location = 0) in vec3 v_normal;
layout(location = 1) in vec3 v_worldPos;

out vec4 fragData0;

void main() {
    fragData0 = vec4(0.0, abs(dot(normalize(v_normal), normalize(-v_worldPos))), 0.0, 1.0);
}
#endif //DEPTH_AND_NORMAL_PASS

#if DO_WATER_SURFACE_BUFFER_PASS
uniform vec4 WorldOrigin;
#ifndef TIME_UNIFORM
#define TIME_UNIFORM
uniform vec4 Time;
#endif

#include "lib/common.glsl"
#include "lib/taau_utils.glsl"
#include "lib/gbuffer_utils.glsl"
#include "lib/materials.glsl"
#include "lib/water_wave.glsl"

layout(location = 0) in vec3 v_normal;
layout(location = 1) in vec3 v_worldPos;
layout(location = 2) in vec3 v_tangent;
layout(location = 3) in vec3 v_bitangent;
layout(location = 4) in vec3 v_lightColor;
layout(location = 5) in vec2 v_lightmapUV;

layout(location = 0) out uvec4 fragData0;
layout(location = 1) out vec4 fragData1;
layout(location = 2) out vec4 fragData2;


void main() {
    vec3 fNormal = gl_FrontFacing ? -v_normal : v_normal;
    fNormal = normalize(fNormal);

    mat3 tbn = mat3(normalize(v_tangent), normalize(v_bitangent), fNormal);

    // gelombang Mirai: tinggi di posisi absolut dunia, beda hingga mengecil dengan jarak (jauh = halus)
    vec2 position = v_worldPos.xz - WorldOrigin.xz;
    // gelombang shader sebelumnya (4 normal map atlas), datar di kejauhan; ruang tangent: x = dunia x, y = dunia z, z = atas
    vec3 wn = waveNormal(position, Time.x);
    wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), smoothstep(WAVE_FADE_START, WAVE_FADE_END, length(v_worldPos))));
    vec3 waterNormal = tbn * vec3(wn.x, wn.z, wn.y);

    uvec2 packedLight = packLight(swLightColor(v_lightColor, v_lightmapUV.r));

    fragData0 = uvec4(0u, packedLight, pack2x8(vec2(1.0, v_lightmapUV.y)));
    fragData1 = vec4(0.0);
    fragData2.xy = ndirToOctSnorm(waterNormal);
    fragData2.zw = calculateMotionVector(
        v_worldPos,
        v_worldPos - u_prevWorldPosOffset.xyz,
        u_viewProj,
        u_prevViewProj
    );
}
#endif //DO_WATER_SURFACE_BUFFER_PASS
#endif //SHADER_STAGE__FRAGMENT
