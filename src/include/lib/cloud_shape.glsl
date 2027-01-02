#ifndef CLOUD_SHAPE_INCLUDED
#define CLOUD_SHAPE_INCLUDED
// fix 281: bentuk awan + transmitansi matahari, dipakai pass akhir (lib/clouds.glsl) DAN froxel (populate_volume.glsl).
// Perlu: common.glsl, float gWet.

#define CLOUD_LAYER 1.0          // 0 = first tile, 1 = second tile
#define CLOUD_BASE_Y 577.0       // cloud base (world height, blocks)
// Faster approach: the cloud layer sinks while the player climbs, so it comes to meet the player sooner.
//   at CLOUD_REF_Y (ground level) the layer is exactly where CLOUD_BASE_Y says, nothing changes;
//   at CLOUD_REACH_Y the cloud base is level with the player (the clouds sit around you).
// Set CLOUD_REACH_Y = CLOUD_BASE_Y to turn it off. The whole layer moves, so it stays consistent for every ray.
#define CLOUD_REF_Y 64.0
#define CLOUD_REACH_Y 360.0
#define CLOUD_SINK_MAX 0.0      // blocks the layer can sink at most
#define CLOUD_UNITS 2.0          // cloud units per block: lower = bigger clouds
#define CLOUD_THICK 1600.0       // thickness in cloud units (/ CLOUD_UNITS = blocks)
#define CLOUD_DETAIL 0.16        // fbm erosion of the edges
#define CLOUD_TEXTURE 0.08       // fbm light / dark variation on the cloud body (0 = flat)
#define CLOUD_SHAFT_STRENGTH 0.05 // light beams between clouds (0 = off)
#define CLOUD_EMPTY_SKIP 3.0       // pengali langkah di kolom tanpa awan (1 = mati)
#define CLOUD_LIGHT_CHEAP_T 0.12   // di balik awan setebal ini cukup 1 sampel cahaya
#define CLOUD_STEPS 72           // safety limit only, the step count follows the ray length
#define CLOUD_LSTEPS 2
#define CLOUD_STEP_MIN 40.0      // finest step (cloud units); raise for more speed
#define CLOUD_STEP_GROW 0.022    // step growth with distance
#define CLOUD_SOFT 0.50          // edge softness (was 0.05)
#define CLOUD_REFL_STEPS 16      // cheaper march for reflections
#define CLOUD_REFL_LSTEPS 2
#define CLOUD_RAY_BLOCK 0.9      // how strongly clouds block the light shafts (0..1)
#define CLOUD_MAXDIST 24000.0
#define CLOUD_SUN_PEAK_LOW 2.0     // luminance of the background where the "sun peak" blocking starts ...
#define CLOUD_SUN_PEAK_HIGH 6.0    // ... and where it is complete (sky ~1 - 3, glare and disc above)
#define CLOUD_SUN_PEAK_FADE 0.25   // how much of the cloud distance fade the sun peak follows (0 = clouds always hide it)
#define CLOUD_EXT 0.05
#define CLOUD_SHADOW_DARK 1.3      // 1 = seperti HTML; lebih besar = bayangan awan lebih gelap
#define CLOUD_TOP_SHADED 0.35      // ambient puncak di sisi yang tidak kena matahari (1 = selalu terang)
#define CLOUD_TOP_LOW_SUN 0.45     // ambient puncak saat matahari rendah / malam
#define CLOUD_FORWARD 0.752          // brightness towards the sun (silver lining)
#define CLOUD_BILLOW 0.968          // height of the 3D Worley bumps (0 = off)
#define CLOUD_BILLOW_SIZE 0.34     // size of the bumps (smaller = finer)
#define CLOUD_BILLOW_SHADE 0.5     // darker creases between the bumps
#define CLOUD_SUN 3.82              // sunlight on the clouds (scene units)
#define CLOUD_AMBIENT 1.0
#define CLOUD_MS1 0.0             // cahaya hamburan ganda (dulu 0.55): kecil = sisi teduh lebih gelap
#define CLOUD_MS2 0.532             // lantai cahaya paling dalam (dulu 0.25)
#define CLOUD_AMB_BOTTOM 0.22      // ambient di dasar awan (dulu 0.5)
#define CLOUD_AMB_TOP 1.566         // ambient di puncak awan (dulu 1.0)
#define CLOUD_SKY_BLEND 0.10       // porsi warna langit di belakang yang menyatu ke awan (0 = mati)
#define CLOUD_WHITE_KNEE 1.8       // terang awan di atas ini ditekan halus (lebih kecil = putih lebih terkontrol)
#define CLOUD_SHAFT_PLANE 0.2      // ketinggian (0..1 dalam lapisan) yang dipakai berkas untuk membaca celah awan
#define CLOUD_SHAFT_MAXDIST 1800.0 // blok: panjang maksimum sampel berkas
#define CLOUD_SKY_AMBIENT 0.35   // irradiance langit baked -> ambient awan
#define CLOUD_LOW_Y0 0.10          // matahari di bawah tinggi ini: cahaya awan penuh mengikuti area Mie (sunrise / sunset)
#define CLOUD_LOW_Y1 0.45          // di atas ini: pencahayaan siang biasa
#define CLOUD_LOW_AWAY 0.246        // cahaya matahari pada awan yang jauh dari matahari saat rendah (kecil = tidak bocor)
#define CLOUD_LOW_NEAR 0.598        // ... pada awan di sekitar matahari
#define CLOUD_PHASE_MAX 2.745        // batas silver lining supaya tidak silau
// fix 282: lobus Mie pada cahaya matahari / bulan langsung di awan
#define CLOUD_MIE_G 0.80           // besar = pendar lebih sempit dan tajam di sekitar matahari
#define CLOUD_MIE 0.35             // kekuatan (0 = mati)
#define CLOUD_MIE_MAX 1.5          // batas supaya tidak silau
#define CLOUD_AMBIENT_NIGHT vec3(0.012, 0.016, 0.028)
#define CLOUD_SHADOW 4.6           // self shadow strength: higher = darker shaded side
#define CLOUD_AIR 0.0000252         // fade into the sky with distance
#define CLOUD_WIND vec2(24.0, 9.0)   // unit / s (2 unit = 1 blok)
#define CLOUD_CHURN 5.0             // speed of the noise moving inside the clouds
#define CLOUD_POS_MODE 0            // camera xz source: 0 = WorldOrigin, 1 = CameraPosition
#define CLOUD_EVO 30.5             // T4_WL_EVO
#define CLOUD_EVO_SCALE 0.5       // speed of the shape change (higher = faster)
#define CLOUD_DEBUG_GRID 0         // 1 = 64 block grid on the cloud base: it must stay still while you walk
#define CLOUD_BOUNCE 0.20
#define CLOUD_WARP 0.0           // domain warp strength (cloud units)
#define CLOUD_RAIN_GAP 0.33        // naik = celah langit saat hujan lebih lebar (0 = tertutup penuh)
#define CLOUD_COVERAGE_RAIN 0.85   // coverage in full rain
#define CLOUD_RAIN_SMOOTH 0.45     // fix 164: hujan = lapisan awan merata, halus. Erosi tepi, benjolan 3D dan variasi terang dikurangi sebesar ini
#define CLOUD_RAIN_AMBIENT 0.75    // fix 164: cahaya langit pada awan hujan (awan kelabu gelap, tanpa cahaya matahari)
#define CLOUD_AIR_RAIN 12.0        // fix 164: awan jauh larut ke kabut lebih cepat saat hujan (pengali CLOUD_AIR)

#define CL_W 16384.0
#define CL_S 3600.0

#include "caustics_atlas.glsl"   // s_CausticsTexture + WorldOrigin

vec3 clSlice(float k, vec2 uv) {
    vec2 px = vec2(mod(k, 8.0), floor(k / 8.0)) * 64.0 + 1.0 + uv * 62.0;
    // bilinear by hand: smooth even if the engine binds this texture with point sampling
    ivec2 size = textureSize(s_CausticsTexture, 0).xy;
    vec2 st = px * vec2(size) / 512.0 - 0.5;
    ivec2 i = ivec2(floor(st));
    vec2 f = st - vec2(i);
    f = mix(f, f * f * (3.0 - 2.0 * f), 0.4);   // smoothstep penuh membuat bidang datar bertingkat
    int l = int(CLOUD_LAYER);
    vec3 a = texelFetch(s_CausticsTexture, ivec3(i, l), 0).rgb;
    vec3 b = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 0), l), 0).rgb;
    vec3 c = texelFetch(s_CausticsTexture, ivec3(i + ivec2(0, 1), l), 0).rgb;
    vec3 d = texelFetch(s_CausticsTexture, ivec3(i + ivec2(1, 1), l), 0).rgb;
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 clWorley(vec3 q, float sc) {
    float nb = max(1.0, floor(CL_W / sc + 0.5));
    vec3 f = fract(vec3(q.x * nb / CL_W, q.y / sc, q.z * nb / CL_W));
    float z = f.y * 64.0;
    float k = floor(z);
    return mix(clSlice(k, f.xz), clSlice(mod(k + 1.0, 64.0), f.xz), z - k);
}

#ifndef TIME_UNIFORM
#define TIME_UNIFORM
uniform vec4 Time;
#endif

// real time in seconds. A clock that the engine does not feed to this pass reads 0, so the sum is the fed one.
// fix 281: Time.x dulu, karena PopulateVolume tidak punya ViewPositionAndTime. Awan dan bayangannya harus satu jam.
float clTime() {
    return Time.x > 0.0 ? Time.x : ViewPositionAndTime.w;
}

// same clock as the water waves, so caustics and waves run together
float waterTime() {
    return ViewPositionAndTime.w > 0.0 ? ViewPositionAndTime.w : Time.x;
}

// waktu perubahan bentuk
float clEvo() {
    return clTime() * CLOUD_EVO * CLOUD_EVO_SCALE;
}

// domain warp: varies slowly, so one value is shared by a view sample and its light samples
vec3 clWarp(vec3 p) {
    if (CLOUD_WARP <= 0.0) return vec3(0.0);
    p.y = CLOUD_THICK * 0.5;   // same warp at every height, otherwise it cuts the cloud into layers
    float t = clEvo();
    return (clWorley(p + vec3(t * 0.7, t * 0.3, -t * 0.5), CL_S * 1.7) - 0.45).xzy * CLOUD_WARP;
}

float clOvercast() { return gWet; }   // zona mati hujan sudah di atmosphere.glsl (RAIN_START)

uniform vec4 CameraPosition;   // engine camera position (uniform override in the material)

// blue noise from the atlas; a new value every frame through the TAA sub pixel offset
float clBlue(vec2 fragCoord, vec2 jitter) {
    // blue noise digeser tiap frame mengikuti jitter TAA (sama dengan POM / berkas), supaya TAA bisa merata-ratakan
    float frame = fract(jitter.x * 4096.0 + jitter.y * 2731.0) * 64.0;
    ivec2 p = ivec2(fragCoord + frame * 5.588238) & 511;
    return texelFetch(s_CausticsTexture, ivec3(p, BLUENOISE_LAYER), 0).r;
}

float gClBump = 0.0;
bool gClEmpty = false;   // sampel terakhir berada di kolom tanpa awan (semua ketinggian)
float gClFbm = 0.5;   // fbm value of the last detailed sample, used for shading

// q = warped position, hf = height in the layer (0..1), soft = edge width
// fix 261: tekstur 3D HTML dipanggang di rand.png (tools/buat_awan.py). Trilinear dihitung sendiri.
#define CL_MAP_LAYER 5           // layer 5..8: peta awan 128x128x64
#define CL_WOR_LAYER 9           // Worley 32^3
#define CL_MAP4_LAYER 10         // layer 10..11: tahap tumbuh ke-4
vec3 clMapSlice(int k, ivec2 i, vec2 f) {
    ivec2 o = ivec2(k % 4, (k / 4) % 4) * 128;
    int l = CL_MAP_LAYER + k / 16;
    ivec2 a = i & 127, b = (i + 1) & 127;   // berulang di x / z
    vec3 c00 = texelFetch(s_CausticsTexture, ivec3(o + a, l), 0).rgb;
    vec3 c10 = texelFetch(s_CausticsTexture, ivec3(o + ivec2(b.x, a.y), l), 0).rgb;
    vec3 c01 = texelFetch(s_CausticsTexture, ivec3(o + ivec2(a.x, b.y), l), 0).rgb;
    vec3 c11 = texelFetch(s_CausticsTexture, ivec3(o + b, l), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}
vec3 clMap(vec3 uv) {
    vec3 p = uv * vec3(128.0, 128.0, 64.0) - 0.5;
    p.z = clamp(p.z, 0.0, 63.0);
    vec3 i = floor(p), f = p - i;
    int k = int(i.z);
    return mix(clMapSlice(k, ivec2(i.xy), f.xy), clMapSlice(min(k + 1, 63), ivec2(i.xy), f.xy), f.z);
}
float clMap4Slice(int k, ivec2 i, vec2 f) {
    int u = k / 3, ch = k - u * 3;
    ivec2 o = ivec2(u % 4, (u / 4) % 4) * 128;
    int l = CL_MAP4_LAYER + u / 16;
    ivec2 a = i & 127, b = (i + 1) & 127;
    vec3 c = mix(mix(texelFetch(s_CausticsTexture, ivec3(o + a, l), 0).rgb, texelFetch(s_CausticsTexture, ivec3(o + ivec2(b.x, a.y), l), 0).rgb, f.x),
                 mix(texelFetch(s_CausticsTexture, ivec3(o + ivec2(a.x, b.y), l), 0).rgb, texelFetch(s_CausticsTexture, ivec3(o + b, l), 0).rgb, f.x), f.y);
    return ch == 0 ? c.r : (ch == 1 ? c.g : c.b);
}
float clMap4(vec3 uv) {
    vec3 p = uv * vec3(128.0, 128.0, 64.0) - 0.5;
    p.z = clamp(p.z, 0.0, 63.0);
    vec3 i = floor(p), f = p - i;
    int k = int(i.z);
    return mix(clMap4Slice(k, ivec2(i.xy), f.xy), clMap4Slice(min(k + 1, 63), ivec2(i.xy), f.xy), f.z);
}
vec2 clWorSlice(int k, ivec2 i, vec2 f) {
    ivec2 o = ivec2(k % 16, k / 16) * 32;
    ivec2 a = i & 31, b = (i + 1) & 31;
    vec2 c00 = texelFetch(s_CausticsTexture, ivec3(o + a, CL_WOR_LAYER), 0).rg;
    vec2 c10 = texelFetch(s_CausticsTexture, ivec3(o + ivec2(b.x, a.y), CL_WOR_LAYER), 0).rg;
    vec2 c01 = texelFetch(s_CausticsTexture, ivec3(o + ivec2(a.x, b.y), CL_WOR_LAYER), 0).rg;
    vec2 c11 = texelFetch(s_CausticsTexture, ivec3(o + b, CL_WOR_LAYER), 0).rg;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}
vec2 clWor(vec3 uv) {
    vec3 p = fract(uv) * 32.0 - 0.5;
    vec3 i = floor(p), f = p - i;
    int k = int(i.z) & 31;
    return mix(clWorSlice(k, ivec2(i.xy), f.xy), clWorSlice((k + 1) & 31, ivec2(i.xy), f.xy), f.z);
}

#define CLOUD_UKURAN 5.0        // "ukuran awan" di HTML
#define ALAS_GELOMBANG 30.0
#define ALAS_LEMBUT 34.0
#define uFase gWet       // di HTML slider hujan; di sini nilai hujan engine (0..1)
// bentuk awan Pulau Naga: peta jarak gumpalan (alas datar) + erosi Worley
float clBody(vec3 q, float hf, float soft, float detail) {
    gClEmpty = false;
    if (hf <= 0.0 || hf >= 1.0) return 0.0;
    vec3 m = q / CLOUD_UKURAN;            // satuan peta asli
    vec3 uv = vec3(m.x / 3600.0, m.y / 640.0, m.z / 3600.0);
    if (uv.y >= 1.0) return 0.0;
    // menuju hujan: awan YANG SAMA tumbuh (4 ukuran dipanggang), lalu menyatu
    float g = smoothstep(0.02, 0.75, uFase) * 3.0, rata = smoothstep(0.62, 0.98, uFase);
    vec3 peta = clMap(uv.xzy);
    float tahap = mix(mix(peta.r, peta.g, clamp(g, 0.0, 1.0)), peta.b, clamp(g - 1.0, 0.0, 1.0));
    if (g > 2.0) tahap = mix(tahap, clMap4(uv.xzy), clamp(g - 2.0, 0.0, 1.0));   // hanya dibaca saat hujan lebat
    float sd = tahap * 300.0 - 200.0;
    sd += (CLOUD_COVERAGE - 0.234) * 160.0 + rata * 85.0;   // sisa celah ditutup oleh tepi awan yang melebar
    sd -= smoothstep(0.80, 1.0, hf) * 140.0;
    if (sd < -110.0) { gClEmpty = true; return 0.0; }
    float churn = clTime() * 0.004;
    float big = clWor((m - vec3(0.0, g * 70.0, 0.0)) / 230.0 + vec3(churn, 0.0, 0.0)).r - 0.58;
    // ALAS = tingkat kondensasi (LCL), bukan potongan: tingginya bergelombang halus mengikuti kelembapan udara naik
    float lembap = clWor(vec3(m.x / 290.0, 0.37, m.z / 290.0)).r - 0.55;   // gelombang lebar
    float acak = clWor(m / 55.0 + vec3(churn * 3.0, 0.0, 0.0)).g - 0.55;  // turbulensi kecil, serabut
    float di_atas = m.y - (40.0 - 24.0 * rata + lembap * ALAS_GELOMBANG * (1.0 + 2.5 * rata)) + acak * (22.0 + 30.0 * rata);
    // udara turbulen dekat alas tidak membentuk kubis; benjolan besar tumbuh di bagian atas
    sd += big * 85.0 * (CLOUD_BILLOW / 0.968) * mix(0.2, 1.0, smoothstep(0.0, 80.0, di_atas)) * (1.0 - 0.15 * rata);
    if (detail > 0.0) {
        float fine = clWor(m / 70.0).g - 0.55;
        sd += fine * 30.0 * (CLOUD_DETAIL / 0.16) * detail;
        gClFbm = 0.5 + fine;
        gClBump = big * 0.4;
    }
    float e = 22.0 * (soft / CLOUD_SOFT) * (1.0 + 0.3 * rata);
    // kadar air cair naik bertahap dari nol di alas (adiabatik): bawah tipis dan lembut, atas padat
    float kadar = smoothstep(-6.0, ALAS_LEMBUT, di_atas);
    return clamp(sd / e, 0.0, 1.0) * kadar * mix(0.35, 1.0, smoothstep(0.0, 90.0, di_atas)) * mix(1.0, 0.55, rata) * CLOUD_DENSITY * 2.0;
}

float clShape(vec3 p, float hf, float detail) {
    if (hf <= 0.0 || hf >= 1.0) return 0.0;
    return clBody(p + clWarp(p), hf, CLOUD_SOFT, detail);
}


// How far the layer has sunk because of the player's height (one value per frame: the camera height).
float cloudSink() {
    float camY = -WorldOrigin.y;                                   // absolute camera height (same convention as clLocal)
    float k = (CLOUD_BASE_Y - CLOUD_REF_Y) / max(CLOUD_REACH_Y - CLOUD_REF_Y, 1.0);
    return clamp((camY - CLOUD_REF_Y) * (k - 1.0), 0.0, CLOUD_SINK_MAX);
}

// block position relative to the camera -> cloud space (y = 0 at the cloud base), wind drift applied
vec3 clLocal(vec3 relPos) {
    vec3 p = relPos - WorldOrigin.xyz;
    p = vec3(p.x, p.y - (CLOUD_BASE_Y - cloudSink()), p.z) * CLOUD_UNITS;
    // xz from the real camera position; falls back to the old value if the engine leaves it at zero
    if (CLOUD_POS_MODE == 1 && dot(CameraPosition.xz, CameraPosition.xz) > 0.0)
        p.xz = (relPos.xz + CameraPosition.xz) * CLOUD_UNITS;
    p.xz -= CLOUD_WIND * clTime();
    return p;
}

// Fraction of the sun / moon light that gets through the clouds, seen from relPos.
#ifndef CLOUD_SUNVIS_STEPS
#define CLOUD_SUNVIS_STEPS 8
#endif
#define CLOUD_SUNVIS_SOFT 0.25     // tepi dilebarkan supaya nilai berubah halus saat bergerak
float cloudSunTransmittanceRaw(vec3 relPos, vec3 ld) {
    vec3 p = clLocal(relPos);
    float t0 = max(-p.y / ld.y, 0.0);
    float t1 = min((CLOUD_THICK - p.y) / ld.y, t0 + 3000.0);
    if (t1 <= t0) return 1.0;
    float dt = (t1 - t0) / float(CLOUD_SUNVIS_STEPS);
    float od = 0.0;
    for (int i = 0; i < CLOUD_SUNVIS_STEPS; i++) {
        vec3 q = p + ld * (t0 + dt * (float(i) + 0.5));
        // warp per sampel, seperti applyClouds (dulu satu warp dari tengah jalur: bayangan bergeser dari awannya)
        od += clBody(q + clWarp(q), q.y / CLOUD_THICK, CLOUD_SOFT + CLOUD_SUNVIS_SOFT, 0.0) * CLOUD_EXT * dt;
    }
    float r = mix(1.0, exp(-od), CLOUD_RAY_BLOCK);
    return mix(1.0, r, smoothstep(0.02, 0.12, ld.y));   // matahari rendah: masuk halus, tidak meloncat
}

// nilai di kamera sama untuk seluruh sinar: hitung sekali per piksel
vec4 gCloudSunCache = vec4(0.0);   // xyz = arah, w = hasil
float cloudSunTransmittance(vec3 relPos, vec3 ld) {
    if (ld.y <= 0.02) return 1.0;
    bool atCamera = dot(relPos, relPos) == 0.0;
    if (atCamera && distance(gCloudSunCache.xyz, ld) < 0.01) return gCloudSunCache.w;
    float r = cloudSunTransmittanceRaw(relPos, ld);
    if (atCamera) gCloudSunCache = vec4(ld, r);
    return r;
}

#endif
