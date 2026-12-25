#ifndef WATER_LIGHT_INCLUDED
#define WATER_LIGHT_INCLUDED

// Vol light (shafts) di air. Caustic di permukaan: lighting prepass (lib/water_wave.glsl, seperti Mirai).
// Include SESUDAH froxel_utils.glsl, uniform Volume* dan s_ScatteringBuffer.

#include "water.glsl"
#include "water_wave.glsl"

#define WATER_SHAFT_STRENGTH 0.5   // terang berkas di air (0 = mati)
// g froxel = integral cahaya matahari di sel AIR sepanjang sinar pandang (diisi populate_volume.glsl)
vec3 froxelWaterRays(vec2 uv, float viewDepth, vec3 dir) {
    if (VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x == 0.0 || VolumeDimensions.z <= 1.0
        || textureSize(s_ScatteringBuffer, 0).x <= 1 || gLig.y <= 0.0) return vec3(0.0);
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    float g = max(san(sampleVolume(s_ScatteringBuffer, vec3(uv, linearToLogDepth(w)), VolumeDimensions.z).g), 0.0);
    float swY;
    vec3 coef = waterSunSource(dir, gLig, swY);
    return coef * (g * UW_BRIGHT * WATER_SHAFT_STRENGTH * (1.0 - gWet));
}

// hamburan udara dari froxel (rumus sama dengan pass akhir). rgb = cahaya, a = transmitansi
vec4 froxelAir(vec2 uv, float viewDepth, vec3 dir, float dist, float keep) {
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    vec4 fog = sampleVolume(s_ScatteringBuffer, vec3(uv, linearToLogDepth(w)), VolumeDimensions.z);
    float media = clamp(1.0 - san(fog.a), 0.0, 1.0);
    float lit = clamp(san(fog.r), 0.0, media);
    float hKm = max(gCamAlt, 1.0) * 0.001;
    float mu = atmGeoMu(dot(dir, gLig), dist * BLOCK_METERS * 0.001);
    vec3 light = 10.0 * atmSunT(hKm, gLig.y) * sunFade(gLig) * atmHG(mu, FOG_G) * (1.0 - 0.9 * gWet);
    vec3 ambient = skyIrradiance(gLig) / (2.0 * PI);
    float mw = moonWeight(gLig);
    if (mw > 0.0) {
        light += mw * ATM_MOON_TINT * 10.0 * atmSunT(hKm, -gLig.y) * atmHG(-mu, FOG_G);
        ambient += mw * ATM_MOON_TINT * skyIrradiance(-gLig) / (2.0 * PI);
    }
    vec3 scatter = atmRainFog(light * (lit * VOL_SHAFT_BOOST) + ambient * media, gWet) * SKY_BRIGHT;
    return vec4(scatter * keep, mix(1.0, 1.0 - media, keep));
}

#endif
