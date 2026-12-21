#ifndef WATER_INCLUDED
#define WATER_INCLUDED

// Air: SATU medium untuk semua pass (dari luar dan dari dalam air).
//   warna = warna * T + FOG * (1 - T),  T = exp(-WATER_EXT * jarak di dalam air)
//   jarak tak hingga (tidak ada geometri) = FOG murni, jadi terrain jauh dan "langit" air menyatu.
// Perlu uniform SunDir, SunColor.

#include "common.glsl"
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

// Tidak tergantung arah: itu yang membuat sambungannya tidak terlihat.
vec3 waterFogColor() {
    vec3 sun, sky;
    calcBaseLighting(SunDir.xyz, -SunDir.xyz, SunColor.r, sun, sky);
    return WATER_SCATTER * (luminance(sun) + luminance(sky)) * WATER_FOG_BRIGHT * waterEye();
}

vec3 waterTransmittance(float d) {
    return exp(-WATER_EXT * max(d, 0.0));
}

vec3 waterFog(vec3 color, float d) {
    vec3 t = waterTransmittance(d);
    return color * t + waterFogColor() * (1.0 - t);
}

// Snell (rumus Mirai): opacity permukaan dilihat dari bawah. 0 = jendela, 1 = warna fog.
float waterSurfaceAlpha(vec3 n, vec3 dir, float dist) {
    if (dot(n, dir) > 0.0) n = -n;    // hadap kamera
    float x = dot(-n, refract(dir, n, WATER_IOR)) * exp(-dist * WATER_WINDOW_FADE);
#if WATER_SNELL_TOP_ONLY
    x *= smoothstep(0.5, 0.8, abs(n.y));
#endif
    return 1.0 - smoothstep(0.0, 1.0, x);
}

// WaterDepth = depth permukaan air; valid kalau ada di depan geometri di belakangnya.
bool waterDepthValid(float wd, float sceneDepth) {
    return wd > 0.01 && wd < 0.9999 && wd <= sceneDepth + 3e-5;
}

#endif
