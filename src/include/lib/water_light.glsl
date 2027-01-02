#ifndef WATER_LIGHT_INCLUDED
#define WATER_LIGHT_INCLUDED

// Vol light (shafts) di air. Caustic di permukaan: lighting prepass (lib/water_wave.glsl, seperti Mirai).
// Include SESUDAH froxel_utils.glsl, uniform Volume* dan s_ScatteringBuffer.

#include "water.glsl"
#include "water_wave.glsl"

#ifndef TIME_UNIFORM
#define TIME_UNIFORM
uniform vec4 Time;
#endif
#define WATER_SHAFT_BEND 0.012     // belokan berkas oleh gelombang (satuan layar, 0 = lurus)
#define WATER_SHAFT_STRENGTH 2.5   // terang berkas di air (0 = mati)
// ---- fix 233: pendar matahari (Mie) di fog air diblokir benda ----
#define WATER_SHAFT_EXT_READ 0.15     // HARUS sama dengan WATER_SHAFT_EXT di populate_volume.glsl
#define WATER_SUNVIS_FLOOR 0.35       // sisa pendar saat jalur teduh penuh (turun = berkas lebih tegas)
#define WATER_SUNVIS_CONTRAST 1.2     // > 1 = beda terang / teduh lebih jelas
// fix 264: froxel beresolusi rendah -> disaring 3x3 (bobot tent) supaya tidak kotak / bulat kasar
float froxelWaterG(vec2 uv, float slice) {
    vec2 px = 1.5 / vec2(textureSize(s_ScatteringBuffer, 0).xy);
    float sum = 0.0;
    for (int j = -1; j <= 1; j++)
        for (int i = -1; i <= 1; i++)
            sum += max(san(sampleVolume(s_ScatteringBuffer, vec3(uv + vec2(float(i), float(j)) * px, slice), VolumeDimensions.z).g), 0.0)
                * float((2 - abs(i)) * (2 - abs(j)));
    return sum / 16.0;
}
float froxelWaterSunVis(vec2 uv, float viewDepth, float rayLen) {
    if (VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x == 0.0 || VolumeDimensions.z <= 1.0
        || textureSize(s_ScatteringBuffer, 0).x <= 1 || gLig.y <= 0.0) return 1.0;
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    float g = froxelWaterG(uv, linearToLogDepth(w));
    // nilai g kalau seluruh jalur kena matahari (integral exp(-ext * s) sepanjang sinar)
    float len = clamp(rayLen, 1.0, VolumeNearFar.y);
    float full = (1.0 - exp(-WATER_SHAFT_EXT_READ * len)) / WATER_SHAFT_EXT_READ;
    float vis = clamp(g / max(full, 1e-4), 0.0, 1.0);
    return mix(WATER_SUNVIS_FLOOR, 1.0, pow(vis, WATER_SUNVIS_CONTRAST));
}

// g froxel = integral cahaya matahari di sel AIR sepanjang sinar pandang (diisi populate_volume.glsl)
vec3 froxelWaterRays(vec2 uv, float viewDepth, vec3 dir) {
    if (VolumeScatteringEnabledAndPointLightVolumetricsEnabled.x == 0.0 || VolumeDimensions.z <= 1.0
        || textureSize(s_ScatteringBuffer, 0).x <= 1 || gLig.y <= 0.0) return vec3(0.0);
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    // fix 281: berkas dibelokkan gelombang yang sama dengan caustic
    vec3 cw = dir * min(viewDepth, 6.0) - WorldOrigin.xyz;
    vec2 bend;
    waterCausticSlope(cw.xz - gLig.xz / max(gLig.y, 0.3) * cw.y, Time.x, 0.0, 1.0, bend);
    float g = froxelWaterG(uv + bend * WATER_SHAFT_BEND, linearToLogDepth(w));
    float swY;
    vec3 coef = waterSunSource(dir, gLig, swY);
    return coef * (g * UW_BRIGHT * WATER_SHAFT_STRENGTH * (1.0 - gWet));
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

// ---- fix 283: hamburan aerosol. S = matahari x fase Mie + langit di arah pandang; hasil = warna * T + S x (1 - T) ----
// Suku ambient = warna langit, jadi benda yang sangat jauh menuju warna langit yang sama (menyatu)
float aerPhase(float mu) { return mix(atmHG(mu, -0.2), atmHG(mu, 0.76), 0.85); }

// matahari / bulan yang dihamburkan. dist (blok) < 0 = langit; benda memakai pengaman atmGeoMu
vec3 aerSunLight(vec3 dir, float dist) {
    float hKm = max(gCamAlt, 1.0) * 0.001;
    float mu = dot(dir, gLig), muM = -mu;
    if (dist >= 0.0) {
        float km = dist * BLOCK_METERS * 0.001;
        mu = atmGeoMu(mu, km);
        muM = atmGeoMu(muM, km);
    }
    vec3 L = 10.0 * atmSunT(hKm, gLig.y) * sunFade(gLig) * aerPhase(mu);
    float mw = moonWeight(gLig);
    if (mw > 0.0) L += mw * ATM_MOON_TINT * 10.0 * atmSunT(hKm, -gLig.y) * aerPhase(muM);
    return coldAir(L, dir.y) * (1.0 - 0.9 * gWet) * SKY_BRIGHT;   // fix 287
}

// integral exp(-max(y - dasar, 0) / H) sepanjang sinar dari a sampai b (y relatif dasar)
float aerPrim(float h, float H) { return h < 0.0 ? h : H * (1.0 - exp(-h / H)); }
float aerColumn(float y0, float ry, float a, float b, float H) {
    float ha = y0 + ry * a, hb = y0 + ry * b;
    if (abs(hb - ha) < 0.05) return (b - a) * exp(-max(0.5 * (ha + hb), 0.0) / H);
    return (aerPrim(hb, H) - aerPrim(ha, H)) / ry;
}

// bagian analitik dari t0 (ujung froxel) sampai t1. rgb = cahaya, a = transmitansi
vec4 aerFar(vec3 dir, float t0, float t1, bool isSky, vec3 sky) {
    t1 = min(t1, AER_MAX_DIST);
    float open = 1.0 - volIndoor();
    if (t1 <= t0 || open <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    float camY = -WorldOrigin.y;
    float H = aerH(gLig.y);
    float ry = isSky ? max(dir.y, 0.0) : dir.y;   // langit di bawah horizon: jalur tidak memanjang ke bawah
    float tau = aerBeta(AER_BASE_Y, gLig.y) * aerColumn(camY - AER_BASE_Y, ry, t0, t1, H) * (1.0 - gWet) * open;
    float T = exp(-tau);
    float vis = aerSunSelf(camY + ry * t0, gLig.y);
#if CLOUD_ENABLED
    vis *= cloudSunTransmittance(vec3(0.0), gLig);
#endif
    return vec4((aerSunLight(dir, isSky ? -1.0 : t1) * vis + sky) * (1.0 - T), T);
}

// bagian froxel (bayangan shadow map + awan ada di kanal r). rgb = cahaya, a = transmitansi
vec4 aerNear(vec4 fog, vec3 dir, float dist, vec3 sky) {
    float media = clamp(1.0 - san(fog.a), 0.0, 1.0);
    float lit = clamp(san(fog.r), 0.0, media);
    float open = 1.0 - volIndoor();
    vec3 S = (aerSunLight(dir, dist) * (lit * VOL_SHAFT_BOOST) + sky * media) * open;
    return vec4(S, 1.0 - media * open);
}

// udara sampai permukaan air: froxel di depan, analitik di belakangnya
vec4 froxelAir(vec2 uv, float viewDepth, vec3 dir, float dist, float keep) {
    float w = clamp((viewDepth - VolumeNearFar.x) / (VolumeNearFar.y - VolumeNearFar.x), 0.0, 1.0);
    vec4 fog = sampleVolume(s_ScatteringBuffer, vec3(uv, linearToLogDepth(w)), VolumeDimensions.z);
    vec3 sky = calcSkyColor(dir);
    float t0 = VolumeNearFar.y / max(abs((u_view * vec4(dir, 0.0)).z), 0.2);
    vec4 farA = aerFar(dir, t0, dist, false, sky);
    vec4 nearA = aerNear(fog, dir, dist, sky);
    vec4 air = vec4(nearA.rgb + farA.rgb * nearA.a, nearA.a * farA.a);
    vec4 dust = volDust(fog.b, viewDepth, dir);
    return vec4((air.rgb * dust.a + dust.rgb) * keep, mix(1.0, air.a * dust.a, keep));
}

#endif
