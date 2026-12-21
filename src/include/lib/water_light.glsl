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

// shafts di segmen air: dari origin (relatif kamera) sepanjang dir
vec3 waterRays(vec3 origin, vec3 dir, float len, vec2 fragCoord, vec4 subPixel) {
    vec3 l = DirectionalLightSourceWorldSpaceDirection.xyz;
    float ll = length(l);
    len = min(len, WATER_RAY_MAX);
    if (ll < 0.5 || len < 0.1) return vec3(0.0);
    l /= ll;
    float up = smoothstep(0.0, 0.1, l.y);
    if (up <= 0.0) return vec3(0.0);
    vec3 sun, sky;
    calcBaseLighting(SunDir.xyz, -SunDir.xyz, SunColor.r, sun, sky);
    float jitter = volJitter(fragCoord, subPixel);
    float dt = len / float(WATER_RAY_STEPS);
    float lit = 0.0;
    for (int i = 0; i < WATER_RAY_STEPS; i++) {
        float t = (float(i) + jitter) * dt;
        vec3 p = origin + dir * t;
        // pola caustic yang sama dengan permukaan, 3 oktaf (12 langkah x 10 oktaf terlalu mahal)
        float strand = (waterCaustic((p + WAVE_WORLD_SIGN * WorldOrigin.xyz).xz, waterTime(), 0.0, CAUSTIC_CONTRAST) - 0.35) * 0.3;   // kaustik shader sebelumnya (Gerstner), disetarakan ke 0..~1
        lit += volShadow(p) * (0.25 + 2.0 * strand) * exp(-WATER_RAY_EXT * t) * dt;
    }
    return sun * WATER_SCATTER * (lit * volPhase(dot(dir, l), 0.5) * up * WATER_RAY_STRENGTH * waterEye());
}

#endif
