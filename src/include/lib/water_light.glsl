#ifndef WATER_LIGHT_INCLUDED
#define WATER_LIGHT_INCLUDED

// Vol light (shafts) di air. Caustic di permukaan: lighting prepass (lib/water_wave.glsl, seperti Mirai).
// Include SESUDAH froxel_utils.glsl, uniform Volume* dan s_ScatteringBuffer.

#include "water.glsl"
#include "water_wave.glsl"

#define WATER_SHAFT_STRENGTH 4.0   // terang berkas di air (1 = skala Mirai, 0 = mati)
// ---- fix 233: pendar matahari (Mie) di fog air diblokir benda ----
#define WATER_SHAFT_EXT_READ 0.28     // HARUS sama dengan WATER_SHAFT_EXT di populate_volume.glsl
#define WATER_SUNVIS_FLOOR 0.12       // sisa pendar saat jalur teduh penuh (turun = berkas lebih tegas)
#define WATER_SUNVIS_CONTRAST 1.6     // > 1 = beda terang / teduh lebih jelas
float froxelWaterSunVis(vec2 uv, float viewDepth, float rayLen) {
    if (VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x == 0.0 || VolumeDimensions.z <= 1.0
        || textureSize(s_ScatteringBuffer, 0).x <= 1 || gLig.y <= 0.0) return 1.0;
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    float g = max(san(sampleVolume(s_ScatteringBuffer, vec3(uv, linearToLogDepth(w)), VolumeDimensions.z).g), 0.0);
    // nilai g kalau seluruh jalur kena matahari (integral exp(-ext * s) sepanjang sinar)
    float len = clamp(rayLen, 1.0, VolumeNearFar.y);
    float full = (1.0 - exp(-WATER_SHAFT_EXT_READ * len)) / WATER_SHAFT_EXT_READ;
    float vis = clamp(g / max(full, 1e-4), 0.0, 1.0);
    return mix(WATER_SUNVIS_FLOOR, 1.0, pow(vis, WATER_SUNVIS_CONTRAST));
}

// fix 273: berkas air cara Mirai (bambosan, MIT: LICENSE_MIRAI), dari froxel, tanpa raymarch per piksel.
// g froxel = integral occlusion * exp(-0.28 * jarak) di sel air (populate_volume.glsl); warna dan fase dihitung di sini.
#define WATER_SHAFT_COEF vec3(0.000203, 0.060810, 0.135335)
#define WATER_SHAFT_G 0.7
vec3 froxelWaterRays(vec2 uv, float viewDepth, vec3 dir) {
    if (VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x == 0.0 || VolumeDimensions.z <= 1.0
        || textureSize(s_ScatteringBuffer, 0).x <= 1 || gLig.y <= 0.0) return vec3(0.0);
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    float g = max(san(sampleVolume(s_ScatteringBuffer, vec3(uv, linearToLogDepth(w)), VolumeDimensions.z).g), 0.0);
    float cost = dot(dir, gLig);
    float gg = WATER_SHAFT_G * WATER_SHAFT_G;
    float ph = (1.0 - gg) / (4.0 * PI * pow(1.0 + gg - 2.0 * WATER_SHAFT_G * cost, 1.5));
    float sun = luminance(10.0 * skySunTrans(gLig)) * 0.01 * smoothstep(0.0, 0.2, gLig.y);
    return WATER_SHAFT_COEF * (ph * sun * g * WATER_SHAFT_STRENGTH * (1.0 - gWet));
}

// ---- fix 216: hamburan tunggal di debu / aerosol dekat kamera (berkas cahaya) ------------------------------------------
// L = E_matahari x fase x sigma x integral(terlihat matahari) ds x transmitansi rata-rata. Satuannya sama dengan cahaya
// permukaan (matahari = 10) dan ditambahkan SEBELUM eksposur, jadi otomatis ikut adaptasi mata.
// sigma dalam 1/blok (skala ruangan, 1 blok = 1 m), bukan skala atmosfer.
#define VOL_DUST_OUT 0.0012      // udara terbuka (naik = berkas luar lebih jelas, tetapi lebih pucat)
#define VOL_DUST_LOW_SUN 3.0     // tambahan debu udara terbuka saat matahari rendah (subuh / senja: 1 + 3 = 4x)
#define VOL_DUST_IN 0.016        // ruangan / gua (udara tertutup lebih berdebu)
#define VOL_DUST_G 0.70          // lobus maju: terang saat menghadap sumber cahaya
#define VOL_DUST_MULTI 0.30      // porsi hamburan ganda (merata ke segala arah), supaya terlihat dari samping
#define VOL_SHELTER_LO 0.25      // skylight kamera di bawah ini = di dalam penuh
#define VOL_SHELTER_HI 0.85      // di atas ini = di luar penuh

float volIndoor() { return 1.0 - smoothstep(VOL_SHELTER_LO, VOL_SHELTER_HI, clamp(CameraLightIntensity.y, 0.0, 1.0)); }

float volDustPhase(float mu) { return mix(atmHG(mu, VOL_DUST_G), 1.0 / (4.0 * PI), VOL_DUST_MULTI); }

// path = kanal b froxel. rgb = cahaya tersebar, a = transmitansi
vec4 volDust(float path, float viewDepth, vec3 dir) {
    // fix 217: subuh / senja udara dekat tanah lebih lembap dan berdebu; fase maju menjaga pendarnya tetap di sekitar matahari
    float lowSun = 1.0 - smoothstep(0.05, 0.45, abs(gLig.y));
    float sigma = mix(VOL_DUST_OUT * (1.0 + VOL_DUST_LOW_SUN * lowSun), VOL_DUST_IN, volIndoor());
    float tau = sigma * min(viewDepth, 32.0);
    float T = exp(-tau);
    float avgT = (1.0 - T) / max(tau, 1e-4);
    float hKm = max(gCamAlt, 1.0) * 0.001;
    float mu = dot(dir, gLig);
    vec3 light = 10.0 * atmSunT(hKm, gLig.y) * sunFade(gLig) * volDustPhase(mu);
    float mw = moonWeight(gLig);
    if (mw > 0.0) light += mw * ATM_MOON_TINT * 10.0 * atmSunT(hKm, -gLig.y) * volDustPhase(-mu);
    return vec4(light * (max(san(path), 0.0) * sigma * avgT * (1.0 - gWet)), T);
}

// hamburan udara dari froxel (rumus sama dengan pass akhir). rgb = cahaya, a = transmitansi
vec4 froxelAir(vec2 uv, float viewDepth, vec3 dir, float dist, float keep) {
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    vec4 fog = sampleVolume(s_ScatteringBuffer, vec3(uv, linearToLogDepth(w)), VolumeDimensions.z);
    float media = clamp(1.0 - san(fog.a), 0.0, 1.0);
    float lit = clamp(san(fog.r), 0.0, media);
    float ambAmt = hazeFroxel(lit, media, hazeTime());
    float hKm = max(gCamAlt, 1.0) * 0.001;
    float mu = atmGeoMu(dot(dir, gLig), dist * BLOCK_METERS * 0.001);
    vec3 light = 10.0 * atmSunT(hKm, gLig.y) * sunFade(gLig) * atmHG(mu, FOG_G) * (1.0 - 0.9 * gWet);
    vec3 ambient = skyIrradiance(gLig) / (2.0 * PI);
    float mw = moonWeight(gLig);
    if (mw > 0.0) {
        light += mw * ATM_MOON_TINT * 10.0 * atmSunT(hKm, -gLig.y) * atmHG(-mu, FOG_G);
        ambient += mw * ATM_MOON_TINT * skyIrradiance(-gLig) / (2.0 * PI);
    }
    vec3 scatter = atmRainFog(light * (lit * VOL_SHAFT_BOOST) + ambient * ambAmt * (1.0 - volIndoor()), gWet) * SKY_BRIGHT;
    vec4 dust = volDust(fog.b, viewDepth, dir);
    return vec4((scatter * dust.a + dust.rgb) * keep, mix(1.0, (1.0 - media) * dust.a, keep));
}

#endif
