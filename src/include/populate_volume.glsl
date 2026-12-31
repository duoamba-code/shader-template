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
uniform vec4 SunDir;
uniform vec4 SunColor;
uniform mat4 u_invViewProj;
uniform mat4 u_proj;
uniform vec4 CameraUnderwaterAndWaterSurfaceBiasAndFalloff;

SAMPLER2D(s_ScreenSpaceWaterFrontFaceDepthAndNormal);
SAMPLER2D(s_ScreenSpaceWaterBackFaceDepthAndNormal);

IMAGE2D_ARRAY_RO(s_CascadedShadowBuffer, r32f);
IMAGE2D_ARRAY_WO(s_ScatteringBufferOut, rgba16f);

#include "lib/common.glsl"
#include "lib/haze.glsl"
#include "lib/froxel_utils.glsl"

// ---- fix 264: bayangan awan di froxel. Dihitung di 8 sudut tiap workgroup lalu diinterpolasi (murah, mulus) ----
#define VOL_CLOUD_SHADOW 1.0    // 0 = awan tidak memengaruhi froxel, 1 = sama dengan bayangan awan di permukaan
#define VOL_CLOUD_STEPS 6       // sampel ke arah matahari (4 = ringan, 8 = sama dengan permukaan)
float gWet = 0.0;
#include "lib/cloud_density.glsl"
shared float sCloudVis[8];

float froxelCloudVis(vec3 cellPos) {
    vec3 uvw = clamp(cellPos / VolumeDimensions.xyz, vec3(0.0), vec3(1.0));
    vec3 wp = volumeToWorld(VolumeNearFar.xy, uvw, u_invViewProj, u_proj);
    vec3 ld = normalize(SunDir.xyz);
    if (ld.y < 0.0) ld = -ld;   // malam: bulan
    if (ld.y <= 0.02) return 1.0;
    return mix(1.0, cloudSunTransmittanceN(wp, ld, VOL_CLOUD_STEPS), VOL_CLOUD_SHADOW);
}

#define WATER_SHAFT_EXT 0.28   // fix 273: sama dengan Mirai
#define VOL_DUST_RANGE 32.0   // blok: debu yang terlihat hanya di sekitar pemain

void main() {
    ivec3 xyz = ivec3(gl_GlobalInvocationID);
    // harus sebelum return apa pun: barrier() wajib dicapai semua invocation
#if CLOUD_ENABLED
    int li = int(gl_LocalInvocationIndex);
    if (li < 8) {
        gWet = rainAmount(1.0 - clamp(SunColor.r, 0.0, 1.0));
        gFase = gWet;
        ivec3 corner = ivec3(li & 1, (li >> 1) & 1, (li >> 2) & 1);
        ivec3 base = ivec3(gl_WorkGroupID * gl_WorkGroupSize);
        sCloudVis[li] = isOverworld(FogSkyBlend.g)
            ? froxelCloudVis(vec3(base + corner * ivec3(gl_WorkGroupSize))) : 1.0;
    }
    memoryBarrierShared();
    barrier();
#endif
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
#if CLOUD_ENABLED
        vec3 f = (vec3(gl_LocalInvocationID) + 0.5) / vec3(gl_WorkGroupSize);
        lit *= mix(mix(mix(sCloudVis[0], sCloudVis[1], f.x), mix(sCloudVis[2], sCloudVis[3], f.x), f.y),
                   mix(mix(sCloudVis[4], sCloudVis[5], f.x), mix(sCloudVis[6], sCloudVis[7], f.x), f.y), f.z);
#endif
        // fix 216: b = panjang jalur KENA MATAHARI dekat kamera (blok), untuk hamburan debu udara di pass akhir
        float dustPath = lit * slant * exp(-length(worldPos) / VOL_DUST_RANGE);
        cell = vec4(sigma * lit, 0.0, dustPath, sigma);

        // sel di badan air (deteksi sama dengan Mirai): r, a = 0; g = cahaya matahari di air
#if TRANSPILE_TARGET__GLSL
        ivec2 wc = ivec2(xyz.xy);
#else
        ivec2 wc = ivec2(xyz.x, int(VolumeDimensions.y) - xyz.y);
#endif
        vec2 ff = texelFetch(s_ScreenSpaceWaterFrontFaceDepthAndNormal, wc, 0).rg;
        float waterDist = uvw.z - ff.r;
        float water = smoothstep(-0.5, 0.5, (waterDist * VolumeDimensions.z * ff.g
            - CameraUnderwaterAndWaterSurfaceBiasAndFalloff.y) / CameraUnderwaterAndWaterSurfaceBiasAndFalloff.z);
        if (water >= 0.0 && waterDist >= 0.0) water = 0.0;
        if (CameraUnderwaterAndWaterSurfaceBiasAndFalloff.x > 0.0) water = 1.0 - water;
        float shaft = lit * exp(-length(worldPos) * WATER_SHAFT_EXT) * slant;
        cell = mix(cell, vec4(0.0, shaft, 0.0, 0.0), clamp(water, 0.0, 1.0));
    }
    imageStore(s_ScatteringBufferOut, xyz, cell);
}
