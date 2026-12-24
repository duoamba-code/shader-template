// PopulateVolume: HANYA media udara. Versi vanilla juga mengisi air (biru), yang melebar keluar dari
// badan air karena resolusi froxel rendah. rgb = hamburan per blok, a = extinction per blok.
// Bayangan dari VolumetricsShadows vanilla (temporal), integrasi oleh VolumeScattering vanilla.

// ukuran grup HARUS sama dengan vanilla per varian ThreadLimit
#if defined(THREAD_LIMIT__LIMITED_AT128) || defined(THREAD_LIMIT__LIMITED_AT_128) || defined(THREADLIMIT__LIMITEDAT128)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 2) in;
#elif defined(THREAD_LIMIT__LIMITED_AT256) || defined(THREAD_LIMIT__LIMITED_AT_256) || defined(THREADLIMIT__LIMITEDAT256)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 4) in;
#elif defined(THREAD_LIMIT__NATIVE) || defined(THREADLIMIT__NATIVE)
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
#else
#error "PopulateVolume: nama macro ThreadLimit tidak dikenal, cek macro dari Lazurite"
#endif

uniform vec4 VolumeDimensions;
uniform vec4 VolumeNearFar;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
uniform vec4 SunDir;
uniform vec4 SunColor;
// pengaturan kabut volumetrik dari file fog resource pack (sama dengan vanilla)
uniform vec4 AirAlbedoExtinction;
uniform vec4 HeightFogScaleBias;
uniform vec4 HenyeyGreensteinG;
uniform vec4 FogAndDistanceControl;
uniform vec4 RenderChunkFogAlpha;

uniform mat4 u_proj;
uniform mat4 u_invViewProj;
#include "lib/common.glsl"
#include "lib/froxel_utils.glsl"

IMAGE2D_ARRAY_RO(s_CascadedShadowBuffer, r32f);
IMAGE2D_ARRAY_WO(s_ScatteringBufferOut, rgba16f);

void main() {
    ivec3 id = ivec3(gl_GlobalInvocationID.xyz);
    if (any(greaterThanEqual(id, ivec3(VolumeDimensions.xyz)))) return;
    vec3 uvw = (vec3(id) + 0.5) / VolumeDimensions.xyz;
    vec3 rel = volumeToWorld(VolumeNearFar.xy, uvw, u_invViewProj, u_proj);
    float dist = length(rel);
    vec3 dir = rel / max(dist, 1e-4);

    vec3 ld = DirectionalLightSourceWorldSpaceDirection.xyz;
    ld /= max(length(ld), 1e-4);
    bool moon = dot(ld, SunDir.xyz) < 0.0;
    vec3 light = moon ? vec3(0.04, 0.06, 0.10)
        : 10.0 * exp(-vec3(0.046, 0.108, 0.265) / (max(ld.y, 0.0) + 0.08));
    light *= smoothstep(0.0, 0.15, ld.y) * rainSunTrans(rainAmount(SunColor.r));

    float height = clamp(HeightFogScaleBias.x * rel.y + HeightFogScaleBias.y, 0.0, 1.0);
    // memudar di ujung jarak render, sama dengan vanilla
    float edge = clamp((dist / max(FogAndDistanceControl.z, 1.0) + RenderChunkFogAlpha.x - FogAndDistanceControl.x)
        * FogAndDistanceControl.y, 0.0, 1.0);
    float ext = height * AirAlbedoExtinction.w * (1.0 - edge);

    float g = clamp(HenyeyGreensteinG.x, 0.0, 0.7);
    float d = max(1.0 + g * g - 2.0 * g * dot(dir, ld), 1e-4);
    float phase = (1.0 - g * g) / (4.0 * PI * d * sqrt(d));

    float lit = imageLoad(s_CascadedShadowBuffer, id).r;
    lit = lit >= 0.0 ? min(lit, 1.0) : 0.0;

    vec3 scatter = AirAlbedoExtinction.rgb * light * (ext * phase * lit * VOL_SHAFT_BOOST);
    if (!(ext >= 0.0 && ext < 1.0 && luminance(scatter) >= 0.0 && luminance(scatter) < 100.0)) {   // NaN / Inf
        scatter = vec3(0.0);
        ext = 0.0;
    }
    imageStore(s_ScatteringBufferOut, id, vec4(scatter, ext));
}
