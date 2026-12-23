// fix 155: permukaan basah saat hujan. Hanya mengubah G-buffer (albedo, roughness, normal);
// SSR dan pantulan PBR di pass berikutnya otomatis mengikutinya.
#define RAIN_WET_ENABLED 1
#define RAIN_WET_DEBUG 0         // 1 = area yang terdeteksi basah diwarnai biru (untuk tes)
#define WET_PUDDLE_TILE 28.0     // blok per satu petak worley (besar = genangan lebih lebar)
#define WET_PUDDLE_LEVEL 0.55    // kecil = genangan lebih banyak
#define WET_PUDDLE_ROUGH 0.05    // jangan 0: roughness 0 dianggap air oleh SSR
#define WET_FILM_ROUGH 0.65      // pengali roughness lapisan basah tipis
#define WET_FILM_DARK 0.88       // pengali albedo lapisan basah tipis
#define WET_PUDDLE_DARK 0.80     // tambahan gelap di genangan

// worley dari atlas rand.png (layer 1, slice pertama 64 px): 4 texelFetch, tanpa hitungan noise
#include "caustics_atlas.glsl"   // s_CausticsTexture + WorldOrigin
#include "common.glsl"          // EPS_4
#ifndef SUNCOLOR_DECLARED
#define SUNCOLOR_DECLARED
uniform vec4 SunColor;
#endif


float wetPuddle(vec2 worldXZ) {
    if (textureSize(s_CausticsTexture, 0).x < 512) return 0.0;   // tekstur tidak di-bind engine: tanpa genangan
    vec2 st = 1.0 + fract(worldXZ / WET_PUDDLE_TILE) * 62.0 - 0.5;
    ivec2 i = ivec2(floor(st));
    vec2 f = st - vec2(i);
    float a = texelFetch(s_CausticsTexture, ivec3(i, 1), 0).r;
    float b = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 0), 1), 0).r;
    float c = texelFetch(s_CausticsTexture, ivec3(i + ivec2(0, 1), 1), 0).r;
    float d = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 1), 1), 0).r;
    float w = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    return smoothstep(WET_PUDDLE_LEVEL, WET_PUDDLE_LEVEL + 0.10, w);
}

// rainRaw = 1 - SunColor.r (nilai yang sama dengan kabut hujan / gWet)
void applyRainWetness(float rainRaw, float skyLight, vec3 faceNormal, vec2 worldXZ, bool puddles,
    inout vec3 albedo, inout vec3 normal, inout float roughness, float metalness) {
    float wet = smoothstep(0.15, 0.95, rainRaw) * smoothstep(0.90, 0.97, skyLight);
    if (wet <= 0.0) return;
    float up = smoothstep(0.6, 0.95, faceNormal.y);
    float film = wet * mix(0.5, 1.0, up);
    albedo *= mix(1.0, WET_FILM_DARK, film * (1.0 - metalness));
    roughness *= mix(1.0, WET_FILM_ROUGH, film);
    if (!puddles || up <= 0.0) return;
    float pud = wetPuddle(worldXZ) * wet * up;
    albedo *= mix(1.0, WET_PUDDLE_DARK, pud * (1.0 - metalness));
    roughness = mix(roughness, WET_PUDDLE_ROUGH, pud);
    normal = normalize(mix(normal, faceNormal, pud));   // air meratakan relief
}

// Dipanggil di pass deferred (di sana SunColor terisi; di prepass G-buffer tidak). Harus di alur seragam (dFdx).
void applyRainDeferred(inout vec4 data, inout vec3 normal, inout float roughness, float skyLight, vec3 worldPos) {
#if RAIN_WET_ENABLED
    vec3 faceN = cross(dFdx(worldPos), dFdy(worldPos));
    faceN /= max(length(faceN), 1e-8);
    if (dot(faceN, worldPos) > 0.0) faceN = -faceN;
    if (all(lessThan(data, vec4(EPS_4)))) return;                       // permukaan air
    float rain = 1.0 - clamp(SunColor.r, 0.0, 1.0);
    bool foliage = (127.0 / 255.0 - data.a) * (255.0 / 127.0) > 0.5;    // daun / tanaman: basah saja
    applyRainWetness(rain, skyLight, faceN, worldPos.xz - WorldOrigin.xz, !foliage,
        data.rgb, normal, roughness, unpackMetalness(data.a));
#if RAIN_WET_DEBUG
    data.rgb = mix(data.rgb, vec3(0.0, 0.3, 1.0), smoothstep(0.15, 0.95, rain) * smoothstep(0.90, 0.97, skyLight));
#endif
#endif
}
