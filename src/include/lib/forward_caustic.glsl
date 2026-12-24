#ifndef FORWARD_CAUSTIC_INCLUDED
#define FORWARD_CAUSTIC_INCLUDED
// Caustic untuk entity & partikel forward (transparan). s_CausticsTexture = textures/rand.png.
// Perlu uniform WorldOrigin, Time, FogAndDistanceControl (ada di material vanilla-nya).
uniform vec4 WorldOrigin;
#ifndef TIME_UNIFORM
#define TIME_UNIFORM
uniform vec4 Time;
#endif

#include "common.glsl"
#include "water_wave.glsl"

#define FORWARD_CAUSTIC 1
#define FORWARD_CAUSTIC_WARP 0.2   // blok: distorsi pola dari tile normal rand.png (layer 0)

// pengali cahaya matahari, sama dengan dasar air di pass deferred saat kamera di dalam air
float forwardCaustic(vec3 worldPos) {
    vec2 p = (worldPos - WorldOrigin.xyz).xz;
    vec2 warp = waveTile(p / 11.0 + vec2(Time.x * 0.01, 0.0), 1) * FORWARD_CAUSTIC_WARP;
    return waterCaustic(p + warp, Time.x, length(worldPos) * 0.0015, CAUSTIC_CONTRAST) + 0.1;
}
#endif
