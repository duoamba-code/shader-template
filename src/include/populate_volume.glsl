// PopulateVolume: isi froxel untuk berkas cahaya. Visibilitas matahari diambil dari
// s_CascadedShadowBuffer (pass VolumetricsShadows VANILLA, sudah temporal). VolumeScattering vanilla mengintegrasinya.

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

uniform mat4 u_proj;
uniform mat4 u_invViewProj;
#include "lib/froxel_utils.glsl"

IMAGE2D_ARRAY_RO(s_CascadedShadowBuffer, r32f);
IMAGE2D_ARRAY_WO(s_ScatteringBufferOut, rgba16f);

void main() {
    ivec3 id = ivec3(gl_GlobalInvocationID.xyz);
    if (any(greaterThanEqual(id, ivec3(VolumeDimensions.xyz)))) return;
    vec3 uvw = (vec3(id) + 0.5) / VolumeDimensions.xyz;
    vec3 rel = volumeToWorld(VolumeNearFar.xy, uvw, u_invViewProj, u_proj);
    float dist = length(rel);
    // rata-rata dengan tetangga (layar + kedalaman) supaya froxel kasar tidak berkedip
    ivec3 last = ivec3(VolumeDimensions.xyz) - 1;
    float lit = imageLoad(s_CascadedShadowBuffer, id).r * 2.0;
    for (int i = 0; i < 6; i++) {
        ivec3 o = ivec3(0);
        o[i >> 1] = (i & 1) == 0 ? -1 : 1;
        lit += imageLoad(s_CascadedShadowBuffer, clamp(id + o, ivec3(0), last)).r;
    }
    lit = clamp(lit / 8.0, 0.0, 1.0);

    // jarak berkas: lebih panjang saat matahari rendah
    float rayDist = mix(192.0, 128.0, smoothstep(0.0, 0.3, abs(DirectionalLightSourceWorldSpaceDirection.y)));
    float dark = (1.0 - lit) * (1.0 - smoothstep(rayDist * 0.7, rayDist, dist));

    if (!(dark >= 0.0 && dark <= 1.0)) dark = 0.0;   // buang NaN / Inf sebelum diintegrasi VolumeScattering

    imageStore(s_ScatteringBufferOut, id, vec4(dark, 0.0, 0.0, 0.0));
}
