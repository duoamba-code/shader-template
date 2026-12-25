// fix 207: PopulateVolume sendiri (susunan mengikuti Mirai, bambosan, MIT: LICENSE_MIRAI). Menggantikan yang vanilla.
// Froxel TIDAK berisi warna: r = kepadatan x bagian yang kena cahaya (0..1), a = kepadatan (per blok).
// Sesudah VolumeScattering: r = integral hamburan berbayangan, a = transmitansi. Warna dan fase dihitung di pass akhir.
#if THREAD_LIMIT__LIMITED_AT128
layout(local_size_x = 8, local_size_y = 8, local_size_z = 2) in;
#endif
#if THREAD_LIMIT__LIMITED_AT256
layout(local_size_x = 8, local_size_y = 8, local_size_z = 4) in;
#endif
#if THREAD_LIMIT__NATIVE
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
#endif

uniform vec4 FogSkyBlend;
uniform vec4 VolumeDimensions;
uniform vec4 VolumeNearFar;
uniform vec4 WorldOrigin;
uniform mat4 u_invViewProj;
uniform mat4 u_proj;

IMAGE2D_ARRAY_RO(s_CascadedShadowBuffer, r32f);
IMAGE2D_ARRAY_WO(s_ScatteringBufferOut, rgba16f);

#include "lib/common.glsl"
#include "lib/haze.glsl"
#include "lib/froxel_utils.glsl"

void main() {
    ivec3 xyz = ivec3(gl_GlobalInvocationID);
    if (any(greaterThanEqual(xyz, ivec3(VolumeDimensions.xyz)))) return;

    vec4 cell = vec4(0.0);   // Nether / End: tanpa medium
    if (isOverworld(FogSkyBlend.g)) {
        vec3 uvw = (vec3(xyz) + 0.5) / VolumeDimensions.xyz;
        vec3 worldPos = volumeToWorld(VolumeNearFar.xy, uvw, u_invViewProj, u_proj);
        // VolumeScattering mengintegrasi sepanjang kedalaman tampilan: dikoreksi ke panjang sinar
        float viewDepth = mix(VolumeNearFar.x, VolumeNearFar.y, logToLinearDepth(uvw.z));
        float slant = clamp(length(worldPos) / max(viewDepth, 0.1), 1.0, 3.0);
        float y = worldPos.y - WorldOrigin.y;
        float altM = max(y - SEA_LEVEL_Y, 0.0) * BLOCK_METERS;
        float sigma = FOG_EXT_BASE * BLOCK_METERS * exp(-altM / FOG_HEIGHT) * slant;   // per blok
        float lit = clamp(imageLoad(s_CascadedShadowBuffer, xyz).r, 0.0, 1.0);
        cell = vec4(sigma * lit, 0.0, 0.0, sigma);
    }
    imageStore(s_ScatteringBufferOut, xyz, cell);
}
