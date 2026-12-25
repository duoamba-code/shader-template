#ifndef WATER_LIGHT_INCLUDED
#define WATER_LIGHT_INCLUDED

// Vol light (shafts) di air. Caustic di permukaan: lighting prepass (lib/water_wave.glsl, seperti Mirai).
// Include SESUDAH volumetric_rays.glsl (volShadow, volJitter) dan clouds.glsl (uniform Time).

#include "water.glsl"
#include "water_wave.glsl"

#define WATER_RAY_STEPS 12
#define WATER_RAY_MAX 32.0
#define WATER_RAY_EXT 0.15
#define WATER_RAY_STRENGTH 0.10

// Berkas di air = penyimpangan dari fog air (waterInscatter), yang menganggap seluruh air terang.
// Integran SAMA dengan fog (koefisien hamburan, Kd, ekstingsi, kedalaman), jadi warnanya identik dengan gradasi fog air:
//   teduh (vis = 0)   -> hamburan hilang, hasil negatif
//   caustic memfokus  -> hamburan lebih terang (rata-rata pola = 1, tidak ada bias kecerahan)
// z0 = kedalaman titik awal (m); luar air: 0. len dan z0 memakai aturan yang sama dengan waterInscatter.
#define WATER_RAY_CAUSTIC 4.0       // kontras pola caustic pada berkas (rata-rata nol)
vec3 waterRays(vec3 origin, vec3 dir, float len, float z0, vec2 fragCoord, vec4 subPixel) {
    vec3 l = DirectionalLightSourceWorldSpaceDirection.xyz;
    float ll = length(l);
    len = min(len, WATER_RAY_MAX);
    if (ll < 0.5 || len < 0.1 || gLig.y <= 0.0) return vec3(0.0);
    z0 = max(z0, waterMinDepth());
    float swY;
    vec3 coef = waterSunSource(dir, gLig, swY);
    float jitter = volJitter(fragCoord, subPixel);
    float dt = len / float(WATER_RAY_STEPS);
    vec3 dev = vec3(0.0);
    for (int i = 0; i < WATER_RAY_STEPS; i++) {
        float t = (float(i) + jitter) * dt;
        vec3 p = origin + dir * t;
        float strand = (waterCaustic((p + WAVE_WORLD_SIGN * WorldOrigin.xyz).xz, waterTime(), 0.0, CAUSTIC_CONTRAST) - 0.35) * 0.3;
        float mod = clamp(1.0 + WATER_RAY_CAUSTIC * strand, 0.0, 3.0);
        float z = max(z0 - dir.y * t, 0.0);
        dev += (volShadow(p) * mod - 1.0) * coef * exp(-WATER_KD * z / swY - WATER_EXT * t) * dt;
    }
    return dev * UW_BRIGHT;
}

#endif
