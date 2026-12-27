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
uniform vec4 VolumeNearFar;

void main() {
    // fix 185: sama dengan vanilla. r = kedalaman muka air dalam koordinat froxel. PopulateVolume memakainya untuk tahu sel mana
    // yang di dalam air; kalau 0, air dianggap mulai dari kamera dan hamburan air bocor ke seluruh kolom (ke tembok / daratan).
    vec4 clip = u_viewProj * vec4(v_worldPos, 1.0);
    vec4 view = u_invProj * vec4(clip.xyz / clip.w, 1.0);
    float linearW = (-view.z / view.w - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x);
    float froxelZ = log(53.598148345947265625 * max(linearW, 0.0) + 1.0) * 0.25;
    vec3 camPos = (u_invView * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
    fragData0 = vec4(froxelZ, abs(dot(normalize(v_normal), normalize(v_worldPos - camPos))), 0.0, 1.0);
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
#define RAIN_RIPPLE_TEXTURE 1
#include "lib/rain_ripple_tex.glsl"
#ifndef SUNCOLOR_DECLARED
#define SUNCOLOR_DECLARED
uniform vec4 SunColor;
#endif
#define WATER_RIPPLE_STRENGTH 0.45   // riak hujan di permukaan air (0 = mati)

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
    // fix 250: riak hujan di muka air. SunColor.r <= 0.001 = tidak terisi: dianggap cerah
    float rain = SunColor.r > 0.001 ? rainAmount(1.0 - clamp(SunColor.r, 0.0, 1.0)) : 0.0;
    float amt = rain * smoothstep(0.65, 0.87, v_lightmapUV.y) * step(0.9, abs(fNormal.y))
        * exp(-length(v_worldPos) * 0.05);
    if (amt > 0.01) {
        vec2 r = rainRippleTex(position, Time.x) * (WATER_RIPPLE_STRENGTH * amt);
        wn = normalize(wn + vec3(r.x, 0.0, r.y));
    }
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
