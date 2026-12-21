#ifndef WATER_LIGHT_INCLUDED
#define WATER_LIGHT_INCLUDED

// Caustic + vol light di air. Include SESUDAH volumetric_rays.glsl (volShadow, volJitter, waterTime).

#include "water.glsl"

#define CAUSTIC_STRENGTH 0.8
#define WATER_RAY_STEPS 12
#define WATER_RAY_MAX 32.0
#define WATER_RAY_EXT 0.15
#define WATER_RAY_STRENGTH 0.10

// pola Mirai (exp(sin) + domain warp); octaves dikurangi untuk ray march
float waterWave(vec2 pos, float time, int octaves) {
    float freq = 1.0, speed = 2.0, angle = 0.0, weight = 1.0, w = 0.0, ws = 0.0;
    pos *= vec2(2.0, 3.5);
    pos.y += time * 2.0;
    for (int i = 0; i < octaves; ++i) {
        vec2 dir = vec2(sin(angle), cos(angle));
        float x = dot(dir, pos) * freq - time * speed;
        float h = exp(sin(x) - 1.0);
        pos -= dir * h * cos(x) * weight;
        w += h * weight;
        ws += weight;
        angle += 1.1;
        weight *= 0.9;
        freq *= 1.12;
        speed *= 1.05;
    }
    return smoothstep(0.2, 1.0, w / ws);
}

// diproyeksikan sepanjang arah matahari yang dibiaskan; relPos = relatif kamera
float waterCaustic(vec3 relPos, vec3 lightDir, int octaves) {
    vec3 p = relPos + WAVE_WORLD_SIGN * WorldOrigin.xyz;
    vec3 r = refract(-lightDir, vec3(0.0, 1.0, 0.0), 0.75);
    vec2 xz = p.xz - r.xz * (p.y / min(r.y, -0.1));
    return waterWave(xz, waterTime(), octaves);
}

vec3 waterApplyCaustic(vec3 color, vec3 relPos, vec3 normal) {
    vec3 l = DirectionalLightSourceWorldSpaceDirection.xyz;
    float len = length(l);
    if (len < 0.5) return color;
    l /= len;
    float k = smoothstep(0.0, 0.1, l.y) * smoothstep(0.0, 0.3, dot(normal, l));
    if (k <= 0.0) return color;
    k *= volShadow(relPos + normal * 0.05) * CAUSTIC_STRENGTH;
    float c = waterCaustic(relPos, l, 10) * 3.14159;
    return color * max(1.0 + (c - 0.5) * k, 0.0);
}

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
        lit += volShadow(p) * (0.25 + 2.0 * waterCaustic(p, l, 3)) * exp(-WATER_RAY_EXT * t) * dt;
    }
    return sun * WATER_SCATTER * (lit * volPhase(dot(dir, l), 0.5) * up * WATER_RAY_STRENGTH * waterEye());
}

#endif
