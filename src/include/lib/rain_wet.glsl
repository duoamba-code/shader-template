// fix 155: permukaan basah saat hujan. Hanya mengubah G-buffer (albedo, roughness, normal);
// SSR dan pantulan PBR di pass berikutnya otomatis mengikutinya.
#define RAIN_WET_ENABLED 1
#define RAIN_WET_DEBUG 0         // 1 = area yang terdeteksi basah diwarnai biru (untuk tes)
// (WET_PUDDLE_TILE / LEVEL / SOFT ada di common.glsl)
#define WET_PUDDLE_ROUGH 0.05    // jangan 0: roughness 0 dianggap air oleh SSR
// (WET_FILM_ROUGH / WET_FILM_DARK / WET_FILM_F0 ada di common.glsl)

// worley dari atlas rand.png (layer 1, slice pertama 64 px): 4 texelFetch, tanpa hitungan noise
#include "caustics_atlas.glsl"   // s_CausticsTexture + WorldOrigin
#include "common.glsl"          // EPS_4
#ifndef SUNCOLOR_DECLARED
#define SUNCOLOR_DECLARED
uniform vec4 SunColor;
#endif


// satu tap worley, bilinear manual: 4 texelFetch dari slice 64 px (uv dalam satuan petak, mengulang)
float wetWorley(vec2 uv) {
    vec2 st = 1.0 + fract(uv) * 62.0 - 0.5;
    ivec2 i = ivec2(floor(st));
    vec2 f = st - vec2(i);
    float a = texelFetch(s_CausticsTexture, ivec3(i, 1), 0).r;
    float b = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 0), 1), 0).r;
    float c = texelFetch(s_CausticsTexture, ivec3(i + ivec2(0, 1), 1), 0).r;
    float d = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 1), 1), 0).r;
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// fix 163: genangan = fbm 3 oktaf dari worley yang sama (12 texelFetch, tanpa hitungan noise). Petak besar membentuk kolam,
// oktaf halus memberi tepi bergerigi alami. Rata-rata / sebaran dihitung dari rand.png: LEVEL 0.52 = ~28% tanah, seperti satu oktaf dulu.
float wetPuddle(vec2 worldXZ, float shape) {
    if (textureSize(s_CausticsTexture, 0).x < 512) return 0.0;   // tekstur tidak di-bind engine: tanpa genangan
    vec2 p = worldXZ / WET_PUDDLE_TILE;
    float n = wetWorley(p);
    n += 0.50 * wetWorley(p * 2.33 + vec2(0.37, 0.11));
    n += 0.25 * wetWorley(p * 5.26 + vec2(0.71, 0.53));
    n *= 1.0 / 1.75;
    n += shape;   // texel rendah terisi dulu, puncak relief tetap muncul
    return smoothstep(WET_PUDDLE_LEVEL, WET_PUDDLE_LEVEL + WET_PUDDLE_SOFT, n);
}

// Hasil terakhir applyRainWetness di piksel ini (0..1), dibaca pass pantulan / indirect supaya genangan dan lapisan basah dibedakan
// SECARA KONTINU (dulu: roughness < 0.35 dianggap genangan, jadi tanah basah biasa ikut jadi cermin putih dengan tepi keras)
float gWetPuddle = 0.0;
float gWetFilm = 0.0;

// rainRaw = 1 - SunColor.r (nilai yang sama dengan kabut hujan / gWet)
void applyRainWetness(float rainRaw, float skyLight, vec3 faceNormal, vec2 worldXZ, bool puddles,
    inout vec3 albedo, inout vec3 normal, inout float roughness, float metalness) {
    gWetPuddle = 0.0;
    gWetFilm = 0.0;
    float wet = rainAmount(rainRaw) * smoothstep(0.90, 0.97, skyLight);
    if (wet <= 0.0) return;
    float up = smoothstep(0.6, 0.95, faceNormal.y);
    float film = wet * mix(0.5, 1.0, up);
    gWetFilm = film;
    // PBR: bahan kasar berpori (menyerap, jadi gelap), bahan halus hampir tidak berubah warnanya
    float porous = smoothstep(0.15, 0.75, roughness);
    // "rendah" 0..1: celah = normal map miring dari muka blok, atau texel gelap (nat, sela batu)
    float tilt = clamp((1.0 - dot(normal, faceNormal)) * 6.0, 0.0, 1.0);
    float dark = clamp((0.40 - dot(albedo, vec3(0.299, 0.587, 0.114))) / 0.30, 0.0, 1.0);
    float low = 0.6 * tilt + 0.4 * dark;
    albedo *= mix(1.0, WET_FILM_DARK, film * (1.0 - metalness) * mix(0.35, 1.0, porous));
    roughness *= mix(1.0, WET_FILM_ROUGH, film);
    if (!puddles || up <= 0.0) return;
    float pud = wetPuddle(worldXZ, WET_PBR_SHAPE * (low - 0.3)) * wet * up;
    float crevice = smoothstep(0.35, 0.80, low) * wet * up * WET_CREVICE;   // air di celah, di mana saja
    pud = max(pud, crevice);
    gWetPuddle = pud;
    albedo *= mix(1.0, WET_PUDDLE_DARK, pud * (1.0 - metalness));
    roughness = mix(roughness, WET_PUDDLE_ROUGH, pud);
    normal = normalize(mix(normal, faceNormal, pud));   // air meratakan relief
}

// Dipanggil di pass deferred (di sana SunColor terisi; di prepass G-buffer tidak). Harus di alur seragam (dFdx).
void applyRainDeferred(inout vec4 data, inout vec3 normal, inout float roughness, float skyLight, vec3 worldPos) {
    gWetPuddle = 0.0;
    gWetFilm = 0.0;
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
    data.rgb = mix(data.rgb, vec3(0.0, 0.3, 1.0), rainAmount(rain) * smoothstep(0.90, 0.97, skyLight));
#endif
#endif
}
