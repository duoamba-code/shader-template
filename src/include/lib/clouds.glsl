#ifndef CLOUDS_INCLUDED
#define CLOUDS_INCLUDED

// Cumulus built at run time from the baked 3D Worley volume (layer CLOUD_LAYER of textures/rand.png).
// Needs common.glsl, atmosphere.glsl (setupAtmosphere already called).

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
// jam bebas (detik): ViewPositionAndTime.w, kalau tidak diisi pakai Time.x
float clTime() {
    return ViewPositionAndTime.w > 0.0 ? ViewPositionAndTime.w : Time.x;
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
#define CLOUD_SUNVIS_STEPS 8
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

// Beams in the haze: 6 points along the view ray look towards the light and check the cloud coverage there.
float cloudShafts(vec3 rd, vec3 ld, vec2 fragCoord, vec2 jitter, float maxDist) {
    float c = max(dot(rd, ld), 0.0);
    float glow = c * c * c * c;
    glow = max(glow - 0.05, 0.0) / 0.95;    // jauh dari matahari: tidak dihitung, tanpa garis batas
    if (CLOUD_SHAFT_STRENGTH <= 0.0 || glow <= 0.0 || ld.y < 0.01) return 0.0;
    // Sampel dibentang dari kamera sampai titik sinar pandang MENEMBUS lapisan awan. Diproyeksikan ke arah matahari,
    // ujung-ujungnya = bayangan awan di kamera dan awan yang terlihat di piksel ini, jadi berkas sejajar dengan celahnya.
    float planeY = CLOUD_THICK * CLOUD_SHAFT_PLANE;
    float below = planeY - clLocal(vec3(0.0)).y;            // unit awan dari kamera ke bidang
    if (below <= 0.0) return 0.0;                           // kamera di atas lapisan
    float tPlane = rd.y > 1e-3 ? below / (rd.y * CLOUD_UNITS) : CLOUD_SHAFT_MAXDIST;
    float tEnd = min(min(tPlane, maxDist), CLOUD_SHAFT_MAXDIST);
    float seg = tEnd / 6.0;
    float lit = 0.0;
    for (int i = 0; i < 6; i++) {
        // sampel tetap (tanpa noise per frame): tidak berkedip
        vec3 p = clLocal(rd * (seg * (float(i) + 0.5)));
        float cover = 0.0;
        for (int k = 0; k < 2; k++) {   // dua ketinggian dalam lapisan, sepanjang arah matahari
            float h = CLOUD_THICK * (k == 0 ? CLOUD_SHAFT_PLANE : 0.5);
            vec3 q = p + ld * (max(h - p.y, 0.0) / max(ld.y, 0.05));
            cover = max(cover, clBody(q + clWarp(q), q.y / CLOUD_THICK, CLOUD_SOFT + 0.25, 0.0) / CLOUD_DENSITY * 2.0);
        }
        lit += 1.0 - clamp(cover, 0.0, 1.0);
    }
    float nearFade = smoothstep(0.0, 500.0, tEnd) * smoothstep(0.01, 0.10, ld.y);          // benda dekat menutup hampir seluruh berkas
    float horizon = smoothstep(0.0, 0.12, below / CLOUD_THICK);
    return glow * lit / 6.0 * nearFade * horizon * CLOUD_SHAFT_STRENGTH;
}

// How much of what lies behind stays visible through the clouds of the last applyClouds() ray (1 = no cloud).
float gCloudViewT = 1.0;

// Composites the clouds over `back`. origin = ray start in blocks relative to the camera. tScene = distance to the surface in blocks (huge for sky).
vec3 applyClouds(vec3 back, vec3 origin, vec3 rd, float tScene, vec2 fragCoord, vec2 jitter,
    int steps, int lsteps) {
    gCloudViewT = 1.0;
    vec3 ro = clLocal(origin);

    float ry = abs(rd.y) < 1e-4 ? 1e-4 : rd.y;
    float a = -ro.y / ry;
    float b = (CLOUD_THICK - ro.y) / ry;
    float t0 = max(min(a, b), 0.0);
    float t1 = min(min(max(a, b), CLOUD_MAXDIST), tScene * CLOUD_UNITS);
    if (t1 <= t0 + 1.0) return back;

    bool moon = gLig.y < 0.0;
    vec3 ld = moon ? -gLig : gLig;
    vec3 amb = max(skyIrradiance(gLig) * CLOUD_SKY_AMBIENT, CLOUD_AMBIENT_NIGHT);
    amb = mix(amb, vec3(luminance(amb)), 0.7 * gWet) * CLOUD_AMBIENT * mix(1.0, CLOUD_RAIN_AMBIENT, gWet);
    vec3 sunT = skySunTrans(ld);
    vec3 sunCol = sunT * (CLOUD_SUN * smoothstep(0.0, 0.1, ld.y))
        * (moon ? ATM_MOON_TINT * 0.05 : vec3(1.0)) * rainSunTrans(gWet);   // fix 164: sama dengan cahaya langsung di tanah
    vec3 bounced = min(mix(amb, back, 0.5), vec3(1.2));   // back can hold the sun disc

    float c = dot(rd, ld);
    float phase = mix(0.96 / (12.566 * pow(1.04 + 0.4 * c, 1.5)),
                      0.36 / (12.566 * pow(1.64 - 1.6 * c, 1.5)), 0.7);

    // sunrise / sunset: warna matahari hanya kuat di area Mie sekitar matahari
    float lowSun = 1.0 - smoothstep(CLOUD_LOW_Y0, CLOUD_LOW_Y1, ld.y);
    float mieArea = smoothstep(-0.1, 1.0, c);
    mieArea *= mieArea;
    float sunWeight = mix(0.3, mix(CLOUD_LOW_AWAY, CLOUD_LOW_NEAR, mieArea), lowSun)
        + min(CLOUD_FORWARD * phase, CLOUD_PHASE_MAX);

    float rnd = clBlue(fragCoord, jitter);
    vec3 sum = vec3(0.0);
    float trans = 1.0;
    float dSum = 0.0;
    float minStep = CLOUD_STEP_MIN * float(CLOUD_STEPS) / float(steps);
    float t = t0;
    float wT0 = -1e6, wT1 = -1e6;
    vec3 w0 = vec3(0.0), w1 = vec3(0.0);

    float fineUntil = t0;   // jangan melompat lagi sebelum titik ini
    float skip = 1.0;

    for (int i = 0; i < steps; i++) {
        if (t >= t1) break;
        // fine near the camera, coarser far away; never stops short of t1
        float dt = max(max(minStep, t * CLOUD_STEP_GROW), (t1 - t) / float(steps - i));
        float stride = min(dt * skip, t1 - t);
        float ts = t + stride * fract(rnd + float(i) * 0.618034);   // tiap langkah beda fase: tanpa pita
        vec3 p = ro + rd * ts;
        float hf = p.y / CLOUD_THICK;
        gClFbm = 0.5;
        gClBump = 0.0;
        if (ts > wT1) {
            float span = max(600.0, ts * 0.15);
            if (ts > wT1 + span) { wT0 = ts; w0 = clWarp(p); } else { wT0 = wT1; w0 = w1; }
            wT1 = wT0 + span;
            w1 = clWarp(ro + rd * wT1);
        }
        vec3 warp = mix(w0, w1, clamp((ts - wT0) / (wT1 - wT0), 0.0, 1.0));
        float soft = CLOUD_SOFT + min(dt * 0.00025, 0.08);
        float dens = clBody(p + warp, hf, soft, 1.0 - smoothstep(4000.0, 7500.0, ts));
        float tex = clamp(1.0 + (CLOUD_TEXTURE * (gClFbm - 0.5) * 3.0 + CLOUD_BILLOW_SHADE * gClBump) * (1.0 - CLOUD_RAIN_SMOOTH * gWet), 0.45, 1.5);
        // lompatan mengenai kolom berawan: jangan maju, ulangi interval ini dengan langkah halus
        if (skip > 1.0 && !gClEmpty) {
            fineUntil = t + stride;
            skip = 1.0;
            continue;
        }
        t += stride;
        skip = (gClEmpty && t >= fineUntil) ? CLOUD_EMPTY_SKIP : 1.0;
        if (dens <= 0.001) continue;

        // ---- shading halus (dari simulasi HTML): 6 sampel cahaya, hamburan ganda 6 oktaf, AO ke atas ----
        float od = 0.0, lt = 0.0, direct = 0.0;
        float sl = 30.0, dist = 0.0;
        float j0 = fract(rnd + float(i) * 0.754878);
        int ls = trans < CLOUD_LIGHT_CHEAP_T ? 2 : 6;
        for (int n = 0; n < ls; n++) {
            vec3 lp = p + ld * (dist + sl * j0);
            float h = lp.y / CLOUD_THICK;
            if (h > 1.0) break;
            od += clBody(lp + warp, h, soft + 0.1, 0.0) * CLOUD_EXT * sl;
            dist += sl; sl *= 2.0;
        }
        od *= CLOUD_SHADOW * CLOUD_SHADOW_DARK;
        float base = sunWeight - min(CLOUD_FORWARD * phase, CLOUD_PHASE_MAX);
        float ow = 1.0, ok = 1.0;
        for (int n = 0; n < 6; n++) {
            float g = ok / (1.0 + od * 0.08);   // makin dalam, fase makin merata
            float ph = mix(atmHG(c, -0.35 * g), atmHG(c, 0.7 * g), 0.7);
            float Tr = 1.0 / (1.0 + od * ok);
            direct += ow * Tr * (base + min(CLOUD_FORWARD * ph, CLOUD_PHASE_MAX));
            lt += ow * Tr;
            ow *= 0.5; ok *= 0.5;
        }
        direct *= 0.83; lt *= 0.83;
        float upD = clBody(p + warp + vec3(0.0, 110.0, 0.0), (p.y + 110.0) / CLOUD_THICK, soft + 0.1, 0.0);
        float ao = 0.3 + 0.7 * exp(-upD * CLOUD_EXT * 300.0);
        // ambient puncak mengikuti matahari: terang hanya bila titik ini kena sinar DAN matahari cukup tinggi
        float sunLit = clamp01(lt / 1.63);
        float topK = mix(CLOUD_TOP_SHADED, 1.0, sunLit) * mix(CLOUD_TOP_LOW_SUN, 1.0, smoothstep(0.0, 0.45, gLig.y));
        float ambK = mix(CLOUD_AMB_BOTTOM, mix(CLOUD_AMB_BOTTOM, CLOUD_AMB_TOP, topK), smoothstep(0.0, 0.7, hf));

        // awan tebal: alasnya hanya menerima sedikit cahaya yang merembes; puncak dan tepi tetap terang
        float tebal = smoothstep(0.12, 0.65, uFase);
        float alas = 1.0 - smoothstep(0.02, 0.45, hf);
        direct *= (1.0 - 0.55 * tebal * alas) * (1.0 - 0.6 * teduh() * (1.0 - smoothstep(0.1, 0.55, hf)));
        // ketebalan lapisan tidak seragam: bagian tebal gelap, bagian tipis lebih tembus cahaya
        vec3 bp = (p + warp) / CLOUD_UKURAN;
        float bercak = clWor(vec3(bp.x / 620.0, 0.83, bp.z / 620.0)).r * 0.65
                     + clWor(bp / 170.0).g * 0.35;
        float tekstur = mix(1.0, 0.35 + 1.5 * smoothstep(0.35, 0.85, bercak), teduh() * (1.0 - smoothstep(0.2, 0.6, hf)));
        direct *= tekstur; ambK *= tekstur;
        ambK *= (1.0 - 0.35 * tebal * alas) * (1.0 - 0.3 * teduh());
        vec3 rad = direct * sunCol + ambK * amb * ao * 0.85
            + bounced * clamp01(1.0 - lt) * CLOUD_BOUNCE * dens * 1.5;
        rad *= vec3(0.95, 0.97, 1.0) * tex;
        float st = exp(-dens * CLOUD_EXT * stride);
        float w = (1.0 - st) * trans;
        sum += rad * w;
        dSum += ts * w;
        trans *= st;
        if (trans < 0.06) break;
    }

    float opacity = 1.0 - clamp01((trans - 0.06) / 0.94);
    trans = 1.0 - opacity;
    if (opacity <= 0.001) return back;
    float dC = dSum / opacity;
    // putih ditekan halus, lalu sedikit warna langit di belakangnya supaya awan menyatu
    float cloudLum = luminance(sum) / opacity;
    if (cloudLum > CLOUD_WHITE_KNEE) {
        float over = cloudLum - CLOUD_WHITE_KNEE;
        sum *= (CLOUD_WHITE_KNEE + over / (1.0 + over / CLOUD_WHITE_KNEE)) / cloudLum;
    }
    sum = mix(sum, min(back, vec3(1.5)) * opacity, CLOUD_SKY_BLEND * smoothstep(1500.0, 7000.0, dC));
    float fade = max(1.0 - exp(-dC * CLOUD_AIR * (1.0 + CLOUD_AIR_RAIN * gWet)), smoothstep(0.65, 1.0, dC / CLOUD_MAXDIST));
    gCloudViewT = mix(trans, 1.0, fade);
    // The sun / moon disc and its glare are 10 - 30x brighter than the sky, so the thin cloud edges (trans 0.2 - 0.6) and the
    // distance fade still left a bright dot shining through the cloud. That bright part ("peak") is blocked much harder:
    // trans^3, and only a small share of the distance fade (clouds in front of the sun stay in front of it).
    // fix 173: pemisahan harus monoton. Dulu peak = back * smoothstep(LOW, HIGH, lum): base TURUN saat langit makin terang
    // (lum 2 -> 6 membuat base 2 -> 0), jadi muncul cincin gelap di sekitar matahari. Sekarang base jenuh halus di HIGH.
    float backLum = max(luminance(back), 1e-4);
    float knee = CLOUD_SUN_PEAK_HIGH - CLOUD_SUN_PEAK_LOW;
    float baseLum = backLum <= CLOUD_SUN_PEAK_LOW ? backLum
        : CLOUD_SUN_PEAK_LOW + knee * (1.0 - exp(-(backLum - CLOUD_SUN_PEAK_LOW) / knee));
    vec3 peak = back * (1.0 - baseLum / backLum);
    vec3 base = back - peak;
    float peakT = trans * trans * trans;
    vec3 outBase = mix(base * trans + sum, base, fade);
    vec3 outPeak = peak * mix(peakT, 1.0, fade * CLOUD_SUN_PEAK_FADE);
    #if CLOUD_DEBUG_GRID
    if (rd.y > 0.01 && ro.y < 0.0) {
        vec2 g = fract((ro.xz + rd.xz * (-ro.y / rd.y)) / (64.0 * CLOUD_UNITS));
        if (min(g.x, g.y) < 0.03) return vec3(1.0, 0.0, 0.0);
    }
#endif
    return (outBase + outPeak) * (1.0 + (rnd - 0.5) * 0.015 * opacity);   // breaks 8 bit banding
}

#endif
