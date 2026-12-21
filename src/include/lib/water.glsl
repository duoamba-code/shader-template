#ifndef WATER_INCLUDED
#define WATER_INCLUDED

// Air: SATU medium untuk semua pass (dari luar dan dari dalam air).
//   warna = warna * T + FOG * (1 - T),  T = exp(-WATER_EXT * jarak di dalam air)
//   jarak tak hingga (tidak ada geometri) = FOG murni, jadi terrain jauh dan "langit" air menyatu.
// Perlu uniform SunDir, SunColor.

#include "common.glsl"
#include "atmosphere.glsl"
#include "lighting.glsl"

#define WATER_EXT vec3(0.85, 0.28, 0.20)                    // Mirai
#define WATER_SCATTER vec3(0.000203, 0.060810, 0.135335)    // Mirai
#define WATER_FOG_BRIGHT 0.30
#define WATER_IOR 1.333
#define WATER_WINDOW_FADE 0.15    // Mirai: jendela Snell memudar dengan jarak ke permukaan
#define WATER_SNELL_TOP_ONLY 0    // 0 = Mirai (semua sisi air), 1 = hanya permukaan datar

#ifdef WATER_EYE_UNIFORM
uniform vec4 CameraLightIntensity;
#endif

float waterEye() {
#ifdef WATER_EYE_UNIFORM
    return clamp(CameraLightIntensity.y, 0.05, 1.0);
#else
    return 1.0;
#endif
}

// Warna fog = SEUS (kode shader sebelumnya, uwSeusFogColor): hue (0.05, 0.8, 1.0), lebih gelap kalau melihat ke bawah, redup oleh cahaya di mata,
// biru gelap makin dalam, kilau menuju matahari. dir = arah sinar (kamera -> piksel).
#define UW_FOG_HUE vec3(0.05, 0.80, 1.00)
#define UW_FOG_BRIGHT 0.22        // kecerahan warna fog x cahaya medium (siang / malam / hujan ikut)
#define UW_FOG_DOWN_MIN 0.45      // lantai faktor gelap-ke-bawah (dir.y * 0.5 + 0.5)
#define UW_EYE_MIN 0.30           // lantai cahaya mata
#define UW_DEPTH_TINT vec3(0.396, 0.7128, 0.99)
#define UW_SUN_SCATTER 1.5        // kilau fog menuju matahari: kenaikan di tengah lobus (1 + ini); lobus halus, tanpa piringan rata
#define UW_SUN_LOBE 5.0           // makin besar = lobus makin sempit
#define UW_SUN_IOR 1.33
vec3 waterFogColor(vec3 dir) {
    vec3 sun, sky;
    calcBaseLighting(SunDir.xyz, -SunDir.xyz, SunColor.r, sun, sky);
    float lum = luminance(sun) + luminance(sky);
    float eye = max(waterEye(), UW_EYE_MIN);
    float upK = max(dir.y * 0.5 + 0.5, UW_FOG_DOWN_MIN);
    vec3 col = UW_FOG_HUE * (lum * UW_FOG_BRIGHT * upK);
    // kilau menuju matahari: sinar matahari di dalam air melawan arah pandang
    vec3 sunW = refract(-gLig, vec3(0.0, 1.0, 0.0), 1.0 / UW_SUN_IOR);
    // lobus cos^n menuju matahari. Dulu 1 / (x * 20 + 0.1) dibatasi 8: di seluruh kerucut ~50 derajat nilainya TERPOTONG di batas itu = piringan
    // terang yang rata dengan tepi lembut (bulatan seperti digambar), dan ia jadi dobel karena warna fog dipakai di pass akhir dan pass air.
    float lobe = pow(clamp(0.5 - 0.5 * dot(sunW, dir), 0.0, 1.0), UW_SUN_LOBE);
    float sunK = smoothstep(0.0, 0.25, gLig.y) * (1.0 - 0.95 * gWet);
    col *= 1.0 + UW_SUN_SCATTER * lobe * sunK;
    col *= eye;
    col *= pow(UW_DEPTH_TINT, vec3(0.2 + (1.0 - eye)));
    return col;
}
// tanpa arah (mendatar)
vec3 waterFogColor() { return waterFogColor(vec3(0.0, 0.0, 1.0)); }

vec3 waterTransmittance(float d) {
    return exp(-WATER_EXT * max(d, 0.0));
}

vec3 waterFog(vec3 color, float d, vec3 dir) {
    vec3 t = waterTransmittance(d);
    return color * t + waterFogColor(dir) * (1.0 - t);
}
vec3 waterFog(vec3 color, float d) { return waterFog(color, d, vec3(0.0, 0.0, 1.0)); }

// Snell (rumus Mirai): opacity permukaan dilihat dari bawah. 0 = jendela, 1 = warna fog.
float waterSurfaceAlpha(vec3 n, vec3 dir, float dist) {
    if (dot(n, dir) > 0.0) n = -n;    // hadap kamera
    float x = dot(-n, refract(dir, n, WATER_IOR)) * exp(-dist * WATER_WINDOW_FADE);
#if WATER_SNELL_TOP_ONLY
    x *= smoothstep(0.5, 0.8, abs(n.y));
#endif
    return 1.0 - smoothstep(0.0, 1.0, x);
}

// Fresnel of the water surface seen from BELOW (water -> air, unpolarised): the share of the light that is reflected back into the water.
// ~2 % in the middle of the Snell window, rising to 1 at the critical angle (48.6 degrees) and 1 beyond it (total internal reflection:
// a perfect mirror, nothing of what is above the surface gets through). n faces the camera, dir = camera -> surface point.
float waterFresnelBelow(vec3 n, vec3 dir) {
    float cosI = clamp(dot(-dir, n), 0.0, 1.0);
    float sinT2 = WATER_IOR * WATER_IOR * (1.0 - cosI * cosI);
    if (sinT2 >= 1.0) return 1.0;
    float cosT = sqrt(1.0 - sinT2);
    float rs = (WATER_IOR * cosI - cosT) / (WATER_IOR * cosI + cosT);
    float rp = (cosI - WATER_IOR * cosT) / (cosI + WATER_IOR * cosT);
    return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}

// WaterDepth = depth permukaan air; valid kalau ada di depan geometri di belakangnya.
bool waterDepthValid(float wd, float sceneDepth) {
    return wd > 0.01 && wd < 0.9999 && wd <= sceneDepth + 3e-5;
}

#endif
