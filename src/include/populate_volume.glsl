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
uniform vec4 SunColor;
uniform vec4 SunDir;
uniform vec4 DirectionalLightSourceWorldSpaceDirection;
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

float gWet;                       // hujan, dipakai bentuk awan
#define CLOUD_SUNVIS_STEPS 4      // sampel awan per sel froxel (turunkan ke 3 kalau berat)
#include "lib/cloud_shape.glsl"   // juga mendeklarasikan s_CausticsTexture, WorldOrigin, Time
#include "lib/water_classic.glsl"

#define FROXEL_CLOUD_SHADOW 1
#define SHAFT_CAUSTIC 1.0         // pola caustic pada berkas air (0 = mati)

#define WATER_SHAFT_EXT 0.15
#define VOL_DUST_RANGE 32.0   // blok: debu yang terlihat hanya di sekitar pemain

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
        // fix 283: aerosol fisik + haze jauh, per blok
        float sunY = normalize(SunDir.xyz).y;
        float dry = 1.0 - rainAmount(1.0 - clamp(SunColor.r, 0.0, 1.0));
        float sigma = (aerBeta(y, sunY) * dry + FOG_EXT_BASE * BLOCK_METERS * exp(-altM / FOG_HEIGHT)) * slant;
        float lit = clamp(imageLoad(s_CascadedShadowBuffer, xyz).r, 0.0, 1.0);
#if FROXEL_CLOUD_SHADOW && CLOUD_ENABLED
        // fix 281: awan menghalangi cahaya froxel
        if (lit > 0.001) {
            gWet = rainAmount(1.0 - clamp(SunColor.r, 0.0, 1.0));
            vec3 sd = normalize(SunDir.xyz);
            if (sd.y < 0.0) sd = -sd;   // malam: bulan
            lit *= cloudSunTransmittance(worldPos, sd);
        }
#endif
        // fix 216: b = panjang jalur KENA MATAHARI dekat kamera (blok), untuk hamburan debu udara di pass akhir
        float dustPath = lit * slant * exp(-length(worldPos) / VOL_DUST_RANGE);
        cell = vec4(sigma * lit * aerSunSelf(y, sunY), 0.0, dustPath, sigma);   // r: bayangan x awan x redaman matahari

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
        // fix 281: berkas air mengikuti caustic (rumus proyeksi sama dengan caustic dasar air)
        if (water > 0.0 && shaft > 0.001) {
            vec3 ld = normalize(DirectionalLightSourceWorldSpaceDirection.xyz);
            vec3 cw = worldPos - WorldOrigin.xyz;
            float c = waterCaustic(cw.xz - ld.xz / max(ld.y, 0.3) * cw.y, Time.x, length(worldPos) * 0.008, 1.0);
            shaft *= mix(1.0, c, SHAFT_CAUSTIC);
        }
        cell = mix(cell, vec4(0.0, shaft, 0.0, 0.0), clamp(water, 0.0, 1.0));
    }
    imageStore(s_ScatteringBufferOut, xyz, cell);
}
