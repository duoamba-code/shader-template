// fix 155: permukaan basah saat hujan. Hanya mengubah G-buffer (albedo, roughness, normal);
// SSR dan pantulan PBR di pass berikutnya otomatis mengikutinya.
#define RAIN_WET_ENABLED 1
#define RAIN_WET_DEBUG 0         // 1 = area yang terdeteksi basah diwarnai biru (untuk tes)
// (WET_PUDDLE_TILE / LEVEL / SOFT ada di common.glsl)
#define WET_PUDDLE_ROUGH 0.05    // jangan 0: roughness 0 dianggap air oleh SSR
// (WET_FILM_* / WET_MIRROR_* ada di common.glsl)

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
float gWetPuddle = 0.0;   // bobot pantulan (genangan ATAU lapisan air)
float gWetPool = 0.0;     // genangan asli saja
float gWetFilm = 0.0;
bool gInWater = false;       // diisi pass sebelum applyRainDeferred: piksel di dalam badan air tidak dibasahi

// satu pembagi untuk pass indirect (mengurangi) dan pass akhir (menambah): tidak dobel, tidak bolong
float wetReflShare(float pk) { return smoothstep(0.08, 0.50, pk); }
// satu gerbang skylight untuk basah DAN pantulannya
float wetSkyGate(float skyLight) { return smoothstep(0.65, 0.87, skyLight); }

// rainRaw = 1 - SunColor.r (nilai yang sama dengan kabut hujan / gWet)
void applyRainWetness(float rainRaw, float skyLight, vec3 faceNormal, vec2 worldXZ, bool puddles,
    inout vec3 albedo, inout vec3 normal, inout float roughness, float metalness) {
    gWetPuddle = 0.0;
    gWetPool = 0.0;
    gWetFilm = 0.0;
    float wet = rainAmount(rainRaw) * wetSkyGate(skyLight) * RAIN_WETNESS;
    if (wet <= 0.0) return;
    float up = smoothstep(0.6, 0.95, faceNormal.y);
    float film = wet * mix(WET_WALL, 1.0, up) * smoothstep(-0.6, -0.1, faceNormal.y);
    if (film <= 0.0) return;
    gWetFilm = film;
    // PBR: bahan kasar berpori menyerap (gelap), bahan halus hampir tidak berubah
    float porous = smoothstep(0.15, 0.75, roughness);
    // "rendah" 0..1: celah = normal map miring dari muka blok, atau texel gelap (nat, sela batu)
    float tilt = clamp((1.0 - dot(normal, faceNormal)) * 6.0, 0.0, 1.0);
    float dark = clamp((0.40 - dot(albedo, vec3(0.299, 0.587, 0.114))) / 0.30, 0.0, 1.0);
    float low = 0.6 * tilt + 0.4 * dark;
    float pud = 0.0;
    float mirror = 0.0;
    if (puddles && up > 0.0) {   // puddles = false untuk daun / tanaman
        pud = wetPuddle(worldXZ, WET_PBR_SHAPE * (low - 0.3)) * wet * up;
        float crevice = smoothstep(0.35, 0.80, low) * wet * up * WET_CREVICE;
        pud = max(pud, crevice);
        mirror = smoothstep(WET_MIRROR_START, 1.0, wet) * up;
    }
    pud *= RAIN_PUDDLE_AMOUNT;
    gWetPool = pud;
    gWetPuddle = max(pud, mirror * WET_MIRROR);
    // gelap: satu kali saja
    float k = (WET_FILM_DARK_POW * film * mix(0.35, 1.0, porous) + WET_PUDDLE_DARK_POW * pud) * (1.0 - metalness);
    albedo = pow(max(albedo, vec3(0.0)), vec3(1.0 + k));
    roughness *= mix(1.0, WET_FILM_ROUGH, film);
    roughness = mix(roughness, min(roughness, WET_MIRROR_ROUGH), mirror);
    roughness = mix(roughness, WET_PUDDLE_ROUGH, pud);
    // air mengisi celah: relief baru rata menjelang basah penuh
    float f2 = film * film;
    normal = normalize(mix(normal, faceNormal, max(pud, WET_FLATTEN * f2 * f2)));
}

// ---- Riak tetes hujan (prosedural, tanpa tekstur) ----
#define RAIN_RIPPLE_STRENGTH 0.60   // 0 = mati
#define RAIN_RIPPLE_CELL 0.55       // blok per satu titik tetes
#define RAIN_RIPPLE_RATE 1.6        // tetes per detik per titik
#ifndef TIME_UNIFORM
#define TIME_UNIFORM
uniform vec4 Time;
#endif

vec3 rippleHash(vec2 c) {
    vec3 p = fract(vec3(c.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return fract((p.xxy + p.yzz) * p.zyx);
}

// kemiringan normal (x, z) dari cincin yang melebar
vec2 rippleLayer(vec2 p, float t) {
    vec2 cell = floor(p), f = fract(p);
    vec3 h = rippleHash(mod(cell, 289.0));
    float age = fract(t * RAIN_RIPPLE_RATE + h.z);
    vec2 v = f - (0.3 + 0.4 * h.xy);
    float d = length(v);
    float x = (d - age * 0.3) * 28.0;                   // posisi terhadap muka gelombang
    float ring = sin(x) * max(0.0, 1.0 - abs(x) / 6.283);
    return v / max(d, 1e-4) * ring * (1.0 - age) * (1.0 - age);
}

vec2 rainRipples(vec2 xz) {
    float t = ViewPositionAndTime.w > 0.0 ? ViewPositionAndTime.w : Time.x;
    vec2 p = xz / RAIN_RIPPLE_CELL;
    // gelombang hujan: kekuatan lapisan kedua bergeser pelan seperti hembusan
    float gust = 0.5 + 0.5 * sin(xz.x * 0.11 + t * 0.9) * sin(xz.y * 0.07 - t * 0.6);
    return rippleLayer(p, t) + rippleLayer(p * 1.37 + vec2(0.43, 0.71), t + 0.37) * gust;
}

// Dipanggil di pass deferred (di sana SunColor terisi; di prepass G-buffer tidak). Harus di alur seragam (dFdx).
void applyRainDeferred(inout vec4 data, inout vec3 normal, inout float roughness, float skyLight, vec3 worldPos) {
    gWetPuddle = 0.0;
    gWetPool = 0.0;
    gWetFilm = 0.0;
#if RAIN_WET_ENABLED
    vec3 faceN = cross(dFdx(worldPos), dFdy(worldPos));
    faceN /= max(length(faceN), 1e-8);
    if (dot(faceN, worldPos) > 0.0) faceN = -faceN;
    float pxSize = length(fwidth(worldPos.xz));                         // untuk meredam riak jauh
    if (gInWater) return;
    if (all(lessThan(data, vec4(EPS_4)))) return;                       // permukaan air
    float rain = 1.0 - clamp(SunColor.r, 0.0, 1.0);
    bool foliage = (127.0 / 255.0 - data.a) * (255.0 / 127.0) > 0.5;    // daun / tanaman: basah saja
    applyRainWetness(rain, skyLight, faceN, worldPos.xz - WorldOrigin.xz, !foliage,
        data.rgb, normal, roughness, unpackMetalness(data.a));
    float flatUp = smoothstep(0.8, 0.98, faceN.y);
    float amt = (gWetPool + 0.3 * gWetFilm * (1.0 - gWetPool)) * flatUp / (1.0 + pxSize * 12.0);
    if (amt > 0.01) {
        vec2 r = rainRipples(worldPos.xz - WorldOrigin.xz) * (RAIN_RIPPLE_STRENGTH * amt);
        normal = normalize(normal + vec3(r.x, 0.0, r.y));
    }
#if RAIN_WET_DEBUG
    data.rgb = mix(data.rgb, vec3(0.0, 0.3, 1.0), rainAmount(rain) * smoothstep(0.90, 0.97, skyLight));
#endif
#endif
}

// ---- fix 220: basah ditulis ke G-buffer di prepass (seperti Mirai), jadi pass SSR membaca roughness yang sudah basah ----
#define RAIN_PREPASS_DEBUG 0   // 1 = biru di tempat hujan terbaca di prepass (tes SunColor)
void applyRainPrepass(inout vec3 albedo, inout vec3 normal, inout float roughness, float metalness, bool foliage,
    float skyLight, vec3 faceN, vec3 worldPos) {
#if RAIN_WET_ENABLED
    float rain = 1.0 - clamp(SunColor.r, 0.0, 1.0);
    vec2 xz = worldPos.xz - WorldOrigin.xz;
    float pxSize = length(fwidth(worldPos.xz));
    applyRainWetness(rain, skyLight, faceN, xz, !foliage, albedo, normal, roughness, metalness);
    float amt = (gWetPool + 0.3 * gWetFilm * (1.0 - gWetPool)) * smoothstep(0.8, 0.98, faceN.y) / (1.0 + pxSize * 12.0);
    if (amt > 0.01) {
        vec2 r = rainRipples(xz) * (RAIN_RIPPLE_STRENGTH * amt);
        normal = normalize(normal + vec3(r.x, 0.0, r.y));
    }
#if RAIN_PREPASS_DEBUG
    albedo = mix(albedo, vec3(0.0, 0.3, 1.0), rainAmount(rain));
#endif
#endif
}
