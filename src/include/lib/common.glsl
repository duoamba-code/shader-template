#ifndef COMMON_INCLUDED
#define COMMON_INCLUDED

// ==========================================================================
//  SETTING SHADER. Ubah angka di bawah, lalu compile ulang.
//  Bagian atas = yang sering diubah. Bagian FUNGSI tidak perlu disentuh.
// ==========================================================================

// ---------------- ANGKA TETAP (jangan diubah) ----------------
#define EPS_4 1e-4
#define EPS_5 1e-5
#define EPS_6 1e-6
#define PI 3.14159265359
#define HALF_PI 1.57079632679
#define INV_PI 0.31830988618
#define LUMA_REC709 vec3(0.2126, 0.7152, 0.0722)
#define MIDDLE_GRAY 0.18

// ---------------- WARNA DARI SUHU (Kelvin, radiasi benda hitam) ----------------
#define TORCH_KELVIN 2100.0        // nyala obor / lentera (turun = lebih merah)
#define TORCH_WB_KELVIN 3400.0     // adaptasi mata di sekitar obor (turun = obor lebih putih, naik = lebih jingga)
#define MOON_KELVIN 4100.0         // cahaya bulan = matahari dipantulkan batuan bulan (5778 = netral)
#define OVERCAST_KELVIN 7000.0     // langit mendung

// Planckian locus (Kim dkk.) -> CIE xy -> RGB linear
vec3 blackbodyRGB(float T) {
    float a = 1000.0 / T;
    float x = T < 4000.0
        ? ((-0.2661239 * a - 0.2343589) * a + 0.8776956) * a + 0.179910
        : ((-3.0258469 * a + 2.1070379) * a + 0.2226347) * a + 0.240390;
    float y = T < 2222.0 ? ((-1.1063814 * x - 1.34811020) * x + 2.18555832) * x - 0.20219683
        : T < 4000.0 ? ((-0.9549476 * x - 1.37418593) * x + 2.09137015) * x - 0.16748867
        : ((3.0817580 * x - 5.87338670) * x + 3.75112997) * x - 0.37001483;
    vec3 xyz = vec3(x / y, 1.0, (1.0 - x - y) / y);
    return max(vec3(dot(xyz, vec3(3.2406, -1.5372, -0.4986)),
                    dot(xyz, vec3(-0.9689, 1.8758, 0.0415)),
                    dot(xyz, vec3(0.0557, -0.2040, 1.0570))), vec3(0.0));
}
// warna sumber bersuhu T dilihat dengan titik putih wb; luminans 1 (mengubah warna, bukan terang)
vec3 kelvinTint(float T, float wb) {
    vec3 c = blackbodyRGB(T) / blackbodyRGB(wb);
    return c / dot(c, LUMA_REC709);
}

// ---------------- GAMBAR: terang / gelap ----------------
#define AE_BIAS 2.0                        // Terang gambar akhir. Naik = lebih terang
#define EXPOSURE_TARGET 0.35               // Titik acuan auto exposure. Naik = gambar lebih gelap
#define EXPOSURE_ADAPT 0.55                // Seberapa kuat mata menyesuaikan diri (0 = mati, 1 = penuh)
#define TONEMAP_EXPOSURE_BIAS 1.85         // Terang kurva warna
#define TONEMAP_SATURATION 1.06            // Kepekatan warna. 1 = asli
#define WARM_WHITE_BALANCE vec3(1.05, 1.0, 0.90) // Warna hangat / dingin (merah, hijau, biru)
#define SUN_INTENSITY 3.183                // Kekuatan cahaya matahari
#define SKY_INTENSITY 1.7                  // Terang langit dan kabut
#define SKY_SATURATION 0.78                // Birunya langit siang (1 = asli)

// ---------------- AIR: gelombang ----------------
#define WATER_CALM 0                       // 1 = air tenang, 0 = bergelombang
#define WATER_CALM_WAVES 0.0               // Saat tenang: tinggi gelombang (0 = rata)
#define WATER_CALM_SPEED 0.35              // Saat tenang: kecepatan gerak
#define WATER_CALM_CAUSTIC 0.45            // Saat tenang: kerapatan caustic
#define WAVE_HEIGHT 0.7                    // Tinggi gelombang
#define WAVE_SLOPE 0.32                    // Kemiringan gelombang. Naik = lebih beriak
#define WAVE_SPEED 1.0                     // Kecepatan gelombang dan caustic
#define WAVE_WIND 0.5236                   // Arah angin (radian)

// ---------------- AIR: pantulan, refraksi, warna ----------------
#define WATER_FRESNEL_POW 3.0              // Naik = dekat pemain makin pudar, cermin hanya di kejauhan
#define WATER_FRESNEL_FULL 1.1             // Naik = lebih cepat jadi cermin penuh
#define WATER_SURF_F0 0.02                 // Pantulan saat melihat lurus ke bawah
#define WATER_REFL_STRENGTH 1.0            // Kekuatan pantulan keseluruhan
#define WATER_SURFACE_ALPHA 0.5            // Kepekatan air dilihat dari atas
#define WATER_ALPHA_MAX 0.65               // Batas kepekatan air dalam
#define REFRACT_AMOUNT 1.4                 // Belokan dasar air (refraksi). 0 = mati
#define WATER_TURBIDITY 4.0                // Kekeruhan air
#define UW_BRIGHT 2.0                      // Terang warna air

// ---------------- CAUSTIC (pola cahaya di dasar air) ----------------
#define CAUSTIC_STRENGTH 1.0               // 0 = mati
#define CAUSTIC_INTENSITY 0.6              // Kekuatan pola
#define CAUSTIC_CONTRAST 1.8               // Naik = garis lebih terang, celah lebih gelap

// ---------------- AWAN dan BERKAS CAHAYA ----------------
#define CLOUD_ENABLED 0                    // 1 = awan hidup, 0 = mati
#define CLOUD_COVERAGE 0.234               // Banyaknya awan
#define CLOUD_DENSITY 0.15                 // Tebalnya awan
#define VOL_ENABLED 1                      // 1 = berkas cahaya hidup, 0 = mati
#define VOL_USE_FROXEL 1                   // fix 183: tetap froxel (temporal dari engine, bukan TAA).  fix 182: 0 = berkas dihitung per piksel (tajam, jitter temporal + TAA), 1 = grid froxel engine (kasar / blur, lebih ringan)
#define VOL_FALLBACK 0                     //  1 = ray march per piksel kalau froxel PopulateVolume kosong (setting game tetap harus menyala)
#define VOL_ON_SKY 1                       // 1 = berkas juga terlihat di langit
#define VOL_SHAFT_BOOST 1.0                // Kejelasan berkas froxel vanilla (1 = sama kuat dengan fisiknya)
#define VOL_RAIN_FADE_END 0.20             // fix 186: nilai hujan engine (1 - SunColor.r) di mana froxel engine sudah MATI. Engine punya kabut hujannya sendiri di froxel; kabut hujan pack
                                           // (rainFogAmount) sudah ada: keduanya bersamaan = kabut dobel (putih menyilaukan saat masuk hujan). 0 = froxel tetap menyala saat hujan
#define METAL_ROUGH_MAX 0.18               // fix 201: kekasaran terbesar untuk logam (naik = logam lebih buram)
#define VOL_DUSK_KEEP 1.0                  // fix 206: froxel tidak perlu dipudarkan saat matahari rendah
#define VOL_AERIAL_SUN 0.6                 // Sisa pendar matahari kabut jarak di depan benda saat froxel aktif (1 = penuh)
#define VOL_STRENGTH 0.11                  // Terang berkas cahaya

// ---------------- HUJAN dan GENANGAN ----------------
// Hujan = langit tertutup awan hujan (nimbostratus). Satu angka "hujan" (gWet, 0..1) dari nilai engine antara RAIN_START dan RAIN_FULL
// menggerakkan semuanya: tebal awan -> cahaya langsung, cahaya langit, warna langit / kabut / air, kabut, awan, genangan.
#define RAIN_START 0.08                    // Nilai hujan engine di bawah ini = cerah
#define RAIN_FULL 0.60                     // Nilai hujan engine di atas ini = hujan penuh (awan paling tebal)
#define RAIN_CLOUD_TAU 3.0                 // Tebal optik awan hujan untuk matahari. Cahaya langsung = exp(-TAU x hujan). 7 = tersisa 0.1%
#define RAIN_AMBIENT_MIN 1.0              // Cahaya langit yang tersisa di bawah awan paling tebal (kegelapan awan, 0..1)
#define RAIN_AMBIENT_DESAT 0.45            // Seberapa abu-abu cahaya langit saat hujan
#define RAIN_SKY_DIM 0.85                  // Terang langit saat hujan (awan gelap)
#define RAIN_FOG_DIM 0.90                  // Terang kabut hujan (kabut lebih terang dari langit dan tanah: kabut putih kelabu, bukan gelap)
#define FOG_HEIGHT_RAIN_MUL 10.0           // Saat hujan kabut naik tinggi (tinggi skala x angka ini). Kabut hujan menutup sampai bukit, bukan hanya dekat laut
#define FOG_EXT_RAIN 0.00025                // Tebal kabut hujan di udara / vol light (1/m)
// kabut hujan jarak dekat (lapisan tersendiri, dalam BLOK)
#define RAIN_NEAR_FOG_DENSITY 0.0090        // kabut = (1 - exp(-jarak x ini))^2: 10% di 64 blok, 29% di 128, 47% di 192, 81% di 384
#define RAIN_NEAR_FOG_START 6.0            // blok di depan kamera yang masih jernih
#define RAIN_NEAR_FOG_MAX 0.65             // porsi kabut tertinggi (1 = benda jauh hilang total)
#define RAIN_HORIZON_LIGHT 1.00            // terang kabut / langit di horizon
#define RAIN_ZENITH_LIGHT 0.55             // terang langit hujan di atas kepala
#define RAIN_CLOUD_DETAIL 0.85             // porsi bentuk awan yang tersisa di langit atas (0 = polos)
// genangan mengikuti PBR
#define RAIN_WETNESS 0.90                  // fix 208: kebasahan keseluruhan (0 = kering, 1 = penuh)
#define RAIN_PUDDLE_AMOUNT 0.70            // fix 208: kekuatan genangan (0 = tanpa genangan)
#define RAIN_SUN_TINT 0.60                 // fix 208: warna langit / kabut hujan ikut warna matahari (senja hangat); 0 = abu netral
#define WET_PBR_SHAPE 0.35                 // pengaruh relief / tekstur pada bentuk genangan (0 = noise saja)
#define WET_CREVICE 0.75                   // air di celah, juga di luar genangan (0 = mati)
#define AE_RAIN_BIAS 0.92                  // Terang gambar saat hujan (auto exposure menutup sebagian redupnya adegan)
#define RAIN_POST_DESAT 0.0               // Warna gambar akhir memudar saat hujan (0 = tidak)
#define RAIN_POST_TINT kelvinTint(OVERCAST_KELVIN, 6500.0) // Warna dingin kelabu saat hujan
#define RAIN_STREAK_SKY 1.4                // Terang garis hujan
#define RAIN_STREAK_ALPHA 0.32             // Jelasnya garis hujan
// fix 188: gelap basah = pangkat warna (gamma), dipakai SATU kali. Area gelap makin pekat, area terang hampir tetap.
#define WET_FILM_DARK_POW 0.40             // 0 = tidak gelap; 0.5 -> 0.39 saat basah penuh
#define WET_PUDDLE_DARK_POW 0.35           // tambahan di genangan
#define WET_WALL 0.70                      // porsi basah dinding (atas = 1, bawah = 0)
#define WET_FLATTEN 0.90                   // normal map rata saat basah (mengikuti film^4)
#define WET_MIRROR 0.45                    // lapisan air saat basah penuh: pantulan SSR + awan di tanah (0 = hanya genangan)
#define WET_MIRROR_START 0.30              // lapisan air mulai muncul di nilai hujan ini (0..1)
#define WET_MIRROR_ROUGH 0.10              // roughness saat lapisan air penuh
#define WET_FILM_SSR_GAIN 1.2              // kekuatan pantulan benda di lapisan air (kali Fresnel)
// pass indirect perlu tahu apakah pass akhir menggambar pantulan basah
#define PBR_CLOUD_REFL 1
#define WET_FILM_ROUGH 0.45                // Roughness permukaan basah x angka ini (kecil = lebih licin)
#define WET_FILM_F0 0.07                   // Pantulan dasar permukaan basah (bukan logam), naik dari 0.04
#define WET_PUDDLE_F0 0.08                 // Pantulan (Fresnel dasar) genangan
#define WET_PUDDLE_F_MAX 0.80              // Fresnel tertinggi pantulan langit di genangan (sudut landai)
#define WET_PUDDLE_SSR 0.90                // Kekuatan pantulan benda (SSR) di genangan
#define WET_FILM_F_MAX 0.28                // Fresnel tertinggi tanah basah di luar genangan
#define WET_PUDDLE_TILE 32.0               // Blok per satu petak fbm genangan (besar = genangan lebih lebar)
#define WET_PUDDLE_LEVEL 0.46              // Batas fbm: kecil = genangan lebih banyak (0.52 = ~28% tanah)
#define WET_PUDDLE_SOFT 0.18               // Lembut tepi genangan (besar = tepi menyatu dengan tanah basah)
#define WATER_RAIN_F0 0.08                 // Air saat hujan: pantulan dasar naik dari WATER_SURF_F0
#define WATER_RAIN_FRESNEL_POW 2.0         // Air saat hujan: eksponen Fresnel (kecil = pantulan lebih cepat naik)
#define WATER_RAIN_FRESNEL_FULL 1.4        // Air saat hujan: lebih cepat jadi cermin penuh
#define WATER_RAIN_TURBID 2.5              // Air saat hujan: tambahan kekeruhan (aliran air hujan), pengali di penuh hujan
#define WATER_RAIN_DESAT 0.55              // Air saat hujan: warna hamburan memudar ke abu-abu
#define WATER_RAIN_DIM 0.70                // Air saat hujan: terang hamburan

// ---------------- BLOK: PBR dan relief ----------------
#define POM_ENABLED 1                      // 1 = relief 3D (parallax) hidup
#define POM_DEPTH 0.15                     // Dalamnya relief (1 = satu blok)
// ---- POM fleksibel: sumber tinggi dipilih otomatis per blok: heightmap -> normal map -> terang warna ----
#define POM_USE_NORMAL 1                   // 1 = pack yang hanya punya normal map (mis. Patrix) ikut timbul
#define POM_USE_ALBEDO 1                   // 1 = tanpa data tinggi sama sekali: tebak dari terang warna (0 = biarkan rata)
#define POM_QUALITY 2                      // 1 = ringan, 2 = sedang, 3 = tinggi
#define POM_DISTANCE 28.0                  // blok: POM hilang di jarak ini

// ---------------- LANJUTAN (jarang diubah) ----------------
#define AMBIENT_LIGHT_MULTIPLIER 1.0       // Cahaya lingkungan
#define SKY_AMBIENT_MULTIPLIER 0.6         // Cahaya dari langit
#define BLOCK_AMBIENT_MULTIPLIER 1.0       // Cahaya obor / lampu
#define EMISSIVE_MATERIAL_INTENSITY 2.5    // Terang blok bercahaya
#define SPECULAR_INTENSITY 1.0             // Kilau blok
#define MIN_ROUGHNESS 0.2                  // Kilau paling tajam (kecil = tajam, bisa kedip)
#define SPECULAR_MAX 24.0                  // Batas kilau
#define NORMAL_STRENGTH 0.90               // Kekuatan normal map
#define USE_VANILLA_AO 0                   // 1 = pakai bayangan sudut bawaan game
#define DIRECT_DIFFUSE_LAMBERT 1           // 1 = cahaya tegas, 0 = lembut
#define RELIEF_BLOCK_STRENGTH 0.45         // Bayangan dari tonjolan
#define SHADOW_LAMBERT_STRENGTH 0.55       // Arah cahaya di dalam bayangan
#define SHADOW_SKY_KEEP 0.60               // Terang di dalam bayangan (kecil = gelap)
// fix 228: sky bounce = cahaya langit yang memantul dari tanah ke sisi samping dan bawah blok
#define SKY_BOUNCE_STRENGTH 0.9            // 0 = mati
#define SKY_BOUNCE_TINT vec3(1.0, 0.86, 0.65)  // warna tanah (hangat)
#define SKY_BOUNCE_FILL 0.08               // porsi untuk muka atas
#define HEMI_AMBIENT_STRENGTH 0.65         // Beda terang atas / samping blok
#define DIRECT_DIFFUSE_ORENNAYAR 1         // 1 = Oren-Nayar (permukaan kasar lebih rata), 0 = Lambert
#define ORENNAYAR_ROUGHNESS 1.0            // pengali kekasaran untuk Oren-Nayar
#define BLOOM_ENABLED 1
#define BLOOM_STRENGTH 0.50                   // kekuatan halo pada slider 50% (100% = dua kali)
#define BLOOM_THRESHOLD 0.05                   // terang pendar (sesudah eksposur) yang mulai terlihat; naik = bloom makin sedikit
#define BLOOM_REF_LUM 2.5                  // luminansi siang terang
#define BLOOM_ADAPT 0.35                   // adegan gelap = bloom lebih kuat, silau = lebih lemah (0 = mati)
#define BLOOM_DEBUG 0                      // 1 = batang nilai BloomParams x y z w di kiri atas
#define SSAO_ENABLED 1
#define SSAO_SAMPLES 8                     // sama dengan SSAO lama
#define SSAO_RADIUS 1.6                    // lebar gradasi sudut (blok)
#define SSAO_STRENGTH 0.9                  // kekuatan
#define SSAO_MIN 0.45                      // paling gelap
#define SSAO_DEBUG 0                       // 1 = tampilkan AO di ambient (terang = terbuka)
#define NORMAL_DIRECT_MIX 0.75             // Pengaruh normal map pada matahari
#define NORMAL_DIRECT_BOOST 1.30           // Batas terang tonjolan
#define NORMAL_DIRECT_HEADROOM 0.10        // Tambahan batas terang
#define ROUGH_SPEC_MAX 0.20               // batas kilau permukaan kasar non-logam (naik = lebih berkilau)
#define DIRECT_SPEC_MAX 8.0                // Batas kilau matahari
#define FOLIAGE_SUBSURFACE 0.85            // Daun tembus cahaya (minimum)
#define FOLIAGE_SSS_WRAP 0.38              // Tembus cahaya daun sepanjang hari
#define FOLIAGE_SSS_BACK 0.45              // Tambahan saat melawan matahari
#define NOON_SIDE_SSS 0.30                 // Isian sisi blok saat siang (0 = mati)
#define NOON_SUN_Y0 0.65                   // Mulai pada tinggi matahari
#define NOON_SUN_Y1 0.92                   // Penuh pada tinggi matahari
#define SSS_THICK_SOFT 1.0                // Kecil = cahaya tembus lebih halus
#define SSS_DIRECT_SOFT 0.35               // Halusnya bayangan daun
#define SSS_FILL_THICK 0.0                 // Pengaruh tebal pada isian sisi blok
#define SSS_LEAK_CUT 0.10                  // Cahaya tembus di bawah porsi ini dibuang (naik = makin tidak bocor)
#define SSS_SHADOW_OFFSET 0.07             // Geser titik baca bayangan (blok)
#define ENGINE_AMBIENT_FLOOR 0.10          // Cahaya minimum dari game
#define SUNMOON_DISC_INTENSITY 3.0         // Terang matahari / bulan di langit
#define STARS_INTENSITY 2.0                // Terang bintang
#define AUTO_EXPOSURE 1                    // 1 = mata menyesuaikan terang otomatis
#define EXPOSURE_MIN 0.6                   // Batas bawah auto exposure
#define EXPOSURE_MAX 1.30                  // Batas atas auto exposure
#define DEBUG_DIMENSION_TINT 0             // Debug dimensi, biarkan 0
#define ADAPT_BLOCK_BOOST 1.8              // Obor lemah diangkat saat gelap
#define ADAPT_DARK_LOW 0.02                // Dianggap gelap total
#define ADAPT_DARK_HIGH 0.18               // Dianggap sudah terang
#define BLOCK_GLOW 3.2                     // Kekuatan cahaya obor di gelap
#define BLOCK_GLOW_CORE 1.2                // Tambahan dekat sumber
#define ADAPT_KNEE 0.8                     // Di atas ini obor tidak diangkat
#define NIGHT_AMBIENT_FLOOR_KEEP 0.10      // Terang minimum malam (kecil = gua gelap)
#define DEFAULT_F0 vec3(0.04)              // Pantulan dasar blok
#define GLASS_F0 vec3(0.07)                // Pantulan kaca
#define WATER_F0 vec3(0.14)                // Pantulan air (dipakai pass blok)
#define HDR_MAX 60.0                       // Batas warna terang
#define HDR_REFL_MAX 24.0                  // Batas terang pantulan
#define FORCE_OVERWORLD 0                  // 1 = selalu anggap Overworld (cegah kedip)

// ================================ FUNGSI ================================

// 0 = siang, 1 = malam (dari tinggi matahari)
float nightFromSunHeight(float h) {
    return 1.0 - smoothstep(-0.22, 0.02, h);
}

// alat bantu kecil
float clamp01(float x) { return clamp(x, 0.0, 1.0); }

// 0 = cerah .. 1 = hujan penuh, dari nilai engine (1 - SunColor.r). Dipakai SEMUA bagian hujan supaya konsisten.
float rainAmount(float engineWet) { return smoothstep(RAIN_START, RAIN_FULL, engineWet); }
// bagian cahaya matahari yang lolos awan hujan (tebal optik RAIN_CLOUD_TAU x hujan)
float rainSunTrans(float rain) { return exp(-RAIN_CLOUD_TAU * rain); }
// bagian cahaya langit (hamburan) yang tersisa di bawah awan hujan
float rainAmbientKeep(float rain) { return mix(1.0, RAIN_AMBIENT_MIN, rain); }
vec3 clamp01(vec3 x) { return clamp(x, vec3(0.0), vec3(1.0)); }

// buang angka rusak (NaN / tak hingga)
float san(float x) { return (x > -1e6 && x < 1e6) ? x : 0.0; }
vec3 san(vec3 x) { return vec3(san(x.x), san(x.y), san(x.z)); }

// bayangan sudut bawaan game
float vanillaAOTerm(float ao) {
#if USE_VANILLA_AO
    return ao;
#else
    return 1.0;
#endif
}

float linearstep(float edge0, float edge1, float x) {
    return clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
}

float luminance(vec3 color) {
    return dot(color, LUMA_REC709);
}

// 0 = siang, 1 = malam (dari warna langit)
float nightFromScatter(vec3 scatterColor) {
    return 1.0 - smoothstep(0.05, 0.20, luminance(scatterColor));
}

// obor makin terasa di tempat gelap
vec3 adaptBlockLight(vec3 blockAmbient, vec3 scatterColor, float skyLightmap) {
    float skyLum = luminance(scatterColor) * skyLightmap * skyLightmap;
    float dark = 1.0 - smoothstep(ADAPT_DARK_LOW, ADAPT_DARK_HIGH, skyLum);
    float level = max(blockAmbient.r, max(blockAmbient.g, blockAmbient.b));
    float knee = 1.0 - smoothstep(0.0, ADAPT_KNEE, level);
    vec3 adapted = blockAmbient * (1.0 + (ADAPT_BLOCK_BOOST - 1.0) * dark * knee);
    // lampu hangat (obor, lentera) diganti warna benda hitam; lampu berwarna lain (jiwa, redstone, laut) tetap.
    // Terang diambil dari kanal terbesar, jadi tidak jadi pudar.
    float hi = max(level, 1e-4);
    float warm = smoothstep(0.05, 0.30, (blockAmbient.r - blockAmbient.b) / hi)
        * smoothstep(0.35, 0.55, blockAmbient.g / max(blockAmbient.r, 1e-4));
    float adaptedHi = max(adapted.r, max(adapted.g, adapted.b));
    adapted = mix(adapted, kelvinTint(TORCH_KELVIN, TORCH_WB_KELVIN) * adaptedHi, warm);
    float core = clamp(level, 0.0, 1.0);
    core *= core * core;
    vec3 glow = adapted * (BLOCK_GLOW + BLOCK_GLOW_CORE * core);
    return mix(adapted, glow, dark);
}

float colorAvg(vec3 color) {
    return (color.r + color.g + color.b) / 3.0;
}

vec3 saturation(vec3 color, float val) {
    return mix(vec3(luminance(color)), color, val);
}

// ubah ruang warna
vec3 fromLinear(vec3 color) {
    color = max(color, vec3(0.0));
    return mix(
        12.92 * color,
        pow(color, vec3(1.0 / 2.4)) * 1.055 - 0.055,
        step(0.0031308, color)
    );
}

vec3 toLinear(vec3 color) {
    color = max(color, vec3(0.0));
    return mix(
        color * 0.07739938080495356,
        pow((color + 0.055) * 0.9478672985781990521327, vec3(2.4)),
        step(0.040449936, color)
    );
}

// batasi warna terlalu terang
vec3 hdrLimit(vec3 c, float maxValue) {
    c = vec3(c.x > 0.0 ? min(c.x, 1e6) : 0.0,
             c.y > 0.0 ? min(c.y, 1e6) : 0.0,
             c.z > 0.0 ? min(c.z, 1e6) : 0.0);
    float m = max(c.x, max(c.y, c.z));
    return m > maxValue ? c * (maxValue / m) : c;
}

// exposure sebelum dan sesudah ditulis ke layar
vec3 preExposeLighting(vec3 color, float luminance) {
    return min(hdrLimit(color, HDR_MAX) * (MIDDLE_GRAY / max(luminance, 1e-4) + EPS_5), vec3(60000.0));
}

vec3 unExposeLighting(vec3 color, float luminance) {
    return color / (MIDDLE_GRAY / max(luminance, 1e-4) + EPS_5);
}

// baca kedalaman
float sampleDepth(sampler2D depthtex, vec2 uv) {
#if TRANSPILE_TARGET__GLSL
    return textureLod(depthtex, uv, 0.0).r * 2.0 - 1.0;
#else
    return textureLod(depthtex, uv, 0.0).r;
#endif
}

// deteksi dimensi
#if FORCE_OVERWORLD
bool isNetherworld(float val) { return false; }
bool isEndworld(float val) { return false; }
bool isOverworld(float val) { return true; }
#else
bool isNetherworld(float val) { return val >= 0.2 && val < 0.3; }
bool isEndworld(float val) { return val >= 0.3 && val < 0.4; }
bool isOverworld(float val) { return !(val >= 0.2 && val < 0.4); }
#endif

// kabut Nether: kerapatan eksponensial + pijar lava dari bawah. Warna per bioma datang dari pack/fogs (FogColor)
#define NETHER_FOG_BRIGHT 0.6    // terang kabut
#define NETHER_GLOW 0.8          // pijar saat melihat ke bawah
#define END_SKY_COLOR vec3(0.004, 0.002, 0.007)
vec3 netherFog(vec3 color, vec3 fogColor, vec3 dir, float dist) {
    vec3 c = max(fogColor, vec3(0.0));
    float hi = max(max(c.r, c.g), c.b);
    float sat = (hi - min(min(c.r, c.g), c.b)) / max(hi, 0.001);
    float density = mix(0.022, 0.012, sat);   // warna kelabu (abu basalt) lebih tebal
    vec3 fogLin = pow(c, vec3(2.2)) * NETHER_FOG_BRIGHT;
    vec3 glow = fogLin * vec3(1.6, 0.9, 0.5) * (NETHER_GLOW * smoothstep(0.15, -0.7, dir.y));
    float f = min(1.0 - exp(-max(dist - 8.0, 0.0) * density), 0.96);
    return mix(color, fogLin + glow, f);
}


// ---- fix 222: SSPT (GI warna + oklusi) di pass SSR ----
#define SSPT_ENABLED 1
#define SSPT_ROUGH_MIN 0.60     // piksel sekasar ini atau lebih = MELACAK GI (satu sinar per texel); di bawahnya tetap SSR. Piksel lebih halus meminjam GI dari texel GI di sekitarnya
#define SSPT_STEPS 16
#define SSPT_DIST 24.0          // fix 225: jangkauan GI (blok). Langkah rapat di dekat, renggang di jauh (kuadrat), ketebalan benda ikut membesar menurut jarak
#define SSPT_HAND_DIST 1.0      // hit lebih dekat dari ini ke kamera diabaikan (tangan)
#define SSPT_THICK 0.35         // tebal benda di layar di dekat kamera (blok)
#define SSPT_THICK_GROW 0.04    // + ini x jarak sinar (blok): hit jauh diterima lebih longgar (GI itu frekuensi rendah)
#define SSPT_MAX_VIEW 96.0      // piksel lebih jauh dari ini (blok) tanpa GI
#define SSPT_GI_SATURATION 1.15 // > 1 = warna pantulan lebih kentara
#define SSPT_GI_LIMIT 1.8      // batas lembut terang GI
#define SSPT_GI_STRENGTH 2.5    // pantulan warna (1 = fisik: rata-rata radiansi hit x albedo)
#define SSPT_GI_MAX 3.0         // batas GI = ini x ambient langit piksel (cegah titik terang dari benda berpendar)
#define SSPT_DEBUG 0            // 1 = tambah GI mentah, 2 = tambah oklusi (putih = tertutup)

// sky bounce: dipakai pass indirect untuk sinar SSPT yang tidak mengenai apa pun
vec3 calcSkyBounce(vec3 scatterColor, float skyLightmap, vec3 normal) {
    float reach = skyLightmap * smoothstep(0.0, 0.5, skyLightmap);
    float down = mix(0.5 - 0.5 * normal.y, 1.0, SKY_BOUNCE_FILL);
    return scatterColor * SKY_BOUNCE_TINT * (reach * down * SKY_AMBIENT_MULTIPLIER * SKY_BOUNCE_STRENGTH);
}

#endif
