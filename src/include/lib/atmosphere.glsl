#ifndef ATMOSPHERE_INCLUDED
#define ATMOSPHERE_INCLUDED

// Atmosfer baked (bedrock_atmos_lut). Bagian tanpa tekstur: transmitansi / irradiance (sky_data.glsl)
// dan aerial perspective. Langit (butuh tekstur) ada di sky_view.glsl.

#include "lib/haze.glsl"
#include "common.glsl"
#include "sky_data.glsl"

#define SKY_ALTITUDE 50.0             // ketinggian kamera (m)
#define SKY_BRIGHT 1.0                // skala radiansi langit + kabut ke scene (1 = fisik, matahari = 10)
// Skala HTML: 1 blok = 24 m, dipakai untuk ketinggian DAN jarak (langit dan kabut memakai satu march)
#define MIE_HAZE 0.6                  // kepekatan aerosol: berlaku ke langit dan kabut sekaligus
                                      // MEDIUM YANG SAMA dipakai langit, kabut benda, pantulan, dan berkas cahaya (bayangan di haze ini)
#define FOG_G 0.75
#define SPACE_STEPS 10                // langkah march langit (HTML: 10); 6 - 8 kalau FPS turun
#define ATM_AIRGLOW vec3(0.0015, 0.0024, 0.0042)
#define ATM_MOON_TINT kelvinTint(MOON_KELVIN, 5778.0)

// arah matahari (y < 0 = malam), hujan 0..1, bawah air 0/1
vec3 gLig;
float gWet;
float gUw;
// fix 261: 0 = cerah / gerimis .. 1 = langit tertutup awan hujan (dari HTML)
float teduh() { return smoothstep(0.55, 0.95, gWet); }
float gCamAlt = SKY_ALTITUDE;         // m; diisi pass yang tahu ketinggian kamera (kabut menipis di ketinggian)
// tinggi skala kabut (m). Hujan = awan rendah dan kabut tebal sampai ratusan blok: skala naik FOG_HEIGHT_RAIN_MUL kali
float fogHeightM() { return FOG_HEIGHT * mix(1.0, FOG_HEIGHT_RAIN_MUL, gWet); }

// fix 213: pengali haze cerah menurut waktu (tinggi dan sisi matahari), transisinya halus
float hazeTime() {
    float low = 1.0 - smoothstep(0.05, 0.45, abs(gLig.y));
    float morning = smoothstep(-0.2, 0.2, gLig.x);
    float night = 1.0 - smoothstep(-0.3, 0.0, gLig.y);
    return 1.0 + low * mix(HAZE_EVENING, HAZE_MORNING, morning) + night * HAZE_NIGHT;
}

// fix 213: kepadatan froxel (dihitung dengan FOG_EXT_BASE) diskalakan k; mengembalikan cahaya ambient yang tersisa
float hazeFroxel(inout float lit, inout float media, float k) {
    float open = media > 1e-5 ? clamp(lit / media, 0.0, 1.0) : 1.0;
    media = 1.0 - pow(max(1.0 - media, 1e-4), k);
    lit = open * media;
    return media * mix(HAZE_SHADE_AMBIENT, 1.0, open);
}

// ---- Transmitansi ke matahari. Pass yang mem-bind rand.png memakai tabel HTML (tinggi + sudut) -----------------------------
#ifndef ATMOS_TEXTURE
#define ATMOS_TEXTURE 0
#endif
#if ATMOS_TEXTURE
#include "caustics_atlas.glsl"
#define SKY_LAYER 3
// bilinear manual: tidak bergantung pada sampler state tekstur
vec3 skyTexel(vec2 px) {
    vec2 p = px - 0.5;
    vec2 f = fract(p);
    ivec2 a = clamp(ivec2(floor(p)), ivec2(0), ivec2(511));
    ivec2 b = min(a + 1, ivec2(511));
    vec3 c00 = texelFetch(s_CausticsTexture, ivec3(a, SKY_LAYER), 0).rgb;
    vec3 c10 = texelFetch(s_CausticsTexture, ivec3(b.x, a.y, SKY_LAYER), 0).rgb;
    vec3 c01 = texelFetch(s_CausticsTexture, ivec3(a.x, b.y, SKY_LAYER), 0).rgb;
    vec3 c11 = texelFetch(s_CausticsTexture, ivec3(b, SKY_LAYER), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}
vec3 spaceTrans(float h, float mu) {
    vec3 t = skyTexel(vec2(384.5 + clamp((mu + 0.4) / 1.4, 0.0, 1.0) * 127.0, sqrt(clamp(h / 100.0, 0.0, 1.0)) * 63.0 + 0.5));
    return t * t * t;
}

#define SKY_SPACE 1
#define SPACE_START_Y 320.0          // di atas Y ini 1 blok = 100 m
#define SPACE_METERS_PER_BLOCK 100.0
#define SPACE_MAX_KM 1000.0
float skyAltKm() {
    float h = SKY_ALTITUDE;
#if SKY_SPACE
    float y = -WorldOrigin.y;
    h = max(h, (min(y, SPACE_START_Y) - SEA_LEVEL_Y) * BLOCK_METERS)
        + max(y - SPACE_START_Y, 0.0) * SPACE_METERS_PER_BLOCK;
#endif
    return min(h * 0.001, SPACE_MAX_KM);
}
float skySpaceness(float hKm) { return smoothstep(12.0, 80.0, hKm); }
#endif

vec3 atmSunT(float h, float mu) {
#if ATMOS_TEXTURE
    return spaceTrans(h, mu);
#else
    return skySunTrans(vec3(sqrt(max(1.0 - mu * mu, 0.0)), mu, 0.0));
#endif
}



void setupAtmosphere(vec3 sunDir, float wet, float underwater) {
    gLig = normalize(sunDir);
    gWet = rainAmount(wet);
    gUw = underwater;
#if ATMOS_TEXTURE
    gCamAlt = skyAltKm() * 1000.0;
#endif
}

float sunFade(vec3 s) { return smoothstep(-0.30, -0.19, s.y); }
float moonWeight(vec3 s) { return 0.024 * (1.0 - smoothstep(-0.15, 0.05, s.y)); }

// Cornette-Shanks (x 4 pi). HANYA untuk volumetric light, tidak untuk kabut jarak.
float atmPhaseMie(float g, float c, float c2) {
    float g2 = g * g;
    float d = max(1.0 + g2 - 2.0 * g * c, 1e-5);
    return 1.5 * (1.0 - g2) * (1.0 + c2) / ((2.0 + g2) * d * sqrt(d));
}

vec2 camSphere(float h, float rdy, float H) {
    float b = (6360.0 + h) * rdy, d = b * b - (h - H) * (12720.0 + h + H);
    if (d < 0.0) return vec2(1e9, -1e9);
    d = sqrt(d);
    return vec2(-b - d, -b + d);
}

// arah untuk fase Mie (nol = pakai arah march); diisi calcSkyColor untuk arah di bawah horizon
vec3 gPhaseRd = vec3(0.0);
// fix 288: bagian Mie matahari dipisah. gMarchMie = dari march terakhir; gSkyMie = dari calcSkyColor terakhir (sudah diberi warna)
vec3 gMarchMie = vec3(0.0);
vec3 gSkyMie = vec3(0.0);

// udara di DEPAN benda yang searah matahari ada di bayangan benda itu: puncak Mie dibatasi (jauh: kembali penuh)
#define ATM_GEO_MU 0.8
float atmGeoMu(float mu, float distKm) {
    float cap = mix(ATM_GEO_MU, 1.0, smoothstep(2.0, 6.0, distKm));
    // fix 201: batas LEMBUT. min() membuat dataran datar bertepi = bulatan kabut di sekitar matahari
    const float knee = 0.4;
    float room = max(cap - knee, 1e-3);
    return mu <= knee ? mu : knee + room * (1.0 - exp(-(mu - knee) / room));
}

// fix 204: pembagian medium. Kabut dekat tanah (dF) sejauh jangkauan froxel milik froxel vol light (berbayangan);
// march analitik hanya menghitung sisanya, jadi tidak dobel. gHazeOwn 0 = semua analitik (froxel mati / refleksi / air).
float gHazeOwn = 0.0;     // 0..1
float gHazeOwnKm = 0.0;   // jarak jangkauan froxel sepanjang sinar (km)

// atmosMarch() HTML: hamburan tunggal di planet bulat, satuan km. Dipakai langit (tmax 1e9) DAN kabut (tmax = jarak).
// Tambahan: lapisan tetes air saat hujan. ground = jarak kena permukaan laut (-1 = tidak kena).
vec3 atmosMarch(float hKm, vec3 rd, vec3 sd, float tmax, int ns, out vec3 T, out float ground) {
    T = vec3(1.0);
    ground = -1.0;
    vec3 ro = vec3(0.0, 6360.0 + hKm, 0.0);
    vec2 a = camSphere(hKm, rd.y, 100.0), g = camSphere(hKm, rd.y, 0.0);
    float t0 = max(a.x, 0.0), t1 = a.y;
    // fix 165: hanya untuk LANGIT. Untuk benda (tmax = jarak) pemotongan ini membuat tanah di bawah horizon tanpa kabut (garis tegas)
    if (tmax >= 1e8 && g.x > 0.0 && g.x < g.y) { ground = g.x; t1 = g.x; }
    if (ground > tmax) ground = -1.0;
    t1 = min(t1, tmax);
    if (t1 <= t0) return vec3(0.0);
    float tc = clamp(-dot(ro, rd), t0, t1);
    // fix 213: langit (tmax tak hingga) hanya kena sebagian haze cerah; kabut hujan tetap utuh
    float fogExt = (FOG_EXT_BASE * hazeTime() * (tmax >= 1e8 ? HAZE_SKY_SHARE : 1.0) + FOG_EXT_RAIN * gWet) * 1000.0;
    float fogHeightKm = fogHeightM() * 0.001;
    vec3 sR = vec3(0.0), sM = vec3(0.0), sF = vec3(0.0), sA = vec3(0.0);
    for (int s = 0; s < 2; s++) {
        float end = s == 0 ? t0 : t1, len = end - tc;
        if (abs(len) < 1e-4) continue;
        vec3 part = vec3(1.0), pr = vec3(0.0), pm = vec3(0.0), pf = vec3(0.0), pa = vec3(0.0);
        for (int i = 0; i < ns; i++) {
            int k = s == 0 ? ns - 1 - i : i;
            float f0 = float(k) / float(ns), f1 = float(k + 1) / float(ns);
            float ta = tc + len * 0.5 * (f0 * f0 + f1 * f1), dt = abs(len) * (f1 * f1 - f0 * f0);
            vec3 p = ro + rd * ta;
            float r = length(p), h = max(r - 6360.0, 0.0);
            float dR = exp(-h / 8.0), dM = exp(-h / 1.836) * MIE_HAZE, dO = max(0.0, 1.0 - abs(h - 25.0) / 15.0);
            float dF = fogExt * exp(-h / fogHeightKm);
            if (gHazeOwn > 0.0) dF *= 1.0 - gHazeOwn * clamp((gHazeOwnKm - (ta - 0.5 * dt)) / max(dt, 1e-6), 0.0, 1.0);
            vec3 e = (vec3(36.888, 85.86, 210.516) * dR + vec3(146.916 * dM) + vec3(4.134, 11.96316, 0.5406) * dO) / 6360.0 + vec3(dF);
            vec3 st = exp(-e * dt), w0 = part * (1.0 - st) / max(e, vec3(1e-7)), w = w0 * atmSunT(h, dot(p, sd) / r);
            pr += w * dR;
            pm += w * dM;
            pf += w * dF;
            pa += w0 * dF;
            part *= st;
        }
        if (s == 0) { sR += pr; sM += pm; sF += pf; sA += pa; T = part; }
        else { sR += T * pr; sM += T * pm; sF += T * pf; sA += T * pa; T *= part; }
    }
    float mu = dot(dot(gPhaseRd, gPhaseRd) > 0.5 ? gPhaseRd : rd, sd), g2 = 0.9076 * 0.9076;
    if (tmax < 1e8) mu = atmGeoMu(mu, tmax);
    float pR = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    float pM = (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * 0.9076 * mu, 1.5));
    float pF = (1.0 - FOG_G * FOG_G) / (4.0 * PI * pow(1.0 + FOG_G * FOG_G - 2.0 * FOG_G * mu, 1.5));
    gMarchMie = 10.0 * sM * 133.56 * pM / 6360.0;
    return 10.0 * (sR * vec3(36.888, 85.86, 210.516) * pR + sM * 133.56 * pM) / 6360.0
        + 10.0 * sF * pF * (1.0 - 0.9 * gWet) + sA * skyIrradiance(sd) / (2.0 * PI);
}

// ---- fix 287: udara dingin. SATU fungsi untuk langit DAN semua hamburan kabut, jadi warnanya selalu menyatu ----
#define AIR_COLD 0.75                          // 0 = warna fisik lama, 1 = penuh kebiruan
#define AIR_COLD_TINT vec3(0.80, 0.97, 1.28)   // arah warna (luminansi dijaga, tidak jadi lebih terang / gelap)
#define AIR_DOWN_DARK 0.70                     // terang udara jauh di bawah horizon (1 = tidak digelapkan)
#define AIR_DOWN_RANGE 0.45                    // -rd.y tempat gelap penuh
vec3 coldAir(vec3 c, float rdy) {
    // matahari rendah: warna senja tetap hangat; hujan: diatur atmRain
    float k = AIR_COLD * mix(0.25, 1.0, smoothstep(0.05, 0.40, gLig.y)) * (1.0 - gWet);
    vec3 tint = AIR_COLD_TINT / dot(AIR_COLD_TINT, vec3(0.2126, 0.7152, 0.0722));
    // mulus dari horizon: di rd.y >= 0 tidak ada perubahan terang, jadi tidak ada garis
    float down = mix(1.0, AIR_DOWN_DARK, smoothstep(0.0, AIR_DOWN_RANGE, -rdy));
    return c * mix(vec3(1.0), tint, k) * down;
}
// fix 208: abu-abu hujan diwarnai transmitansi matahari (luminansi tetap): siang netral, senja hangat, malam netral
vec3 rainTint() {
    vec3 t = atmSunT(max(gCamAlt, 1.0) * 0.001, max(gLig.y, 0.0));
    t = min(t / max(luminance(t), 1e-3), vec3(2.0));
    return mix(vec3(1.0), t, RAIN_SUN_TINT * smoothstep(-0.05, 0.10, gLig.y));
}

// hujan: warna hamburan memudar ke abu-abu (sama untuk langit dan kabut)
vec3 atmRain(vec3 c, float wet) { return wet > 0.0 ? mix(c, rainTint() * (luminance(c) * RAIN_SKY_DIM), wet * 0.80) : c; }
// kabut hujan: abu-abu seperti langit, tetapi lebih terang (RAIN_FOG_DIM): benda jauh larut ke putih kelabu
vec3 atmRainFog(vec3 c, float wet) { return wet > 0.0 ? mix(c, rainTint() * (luminance(c) * RAIN_FOG_DIM), wet) : c; }

// bagian cahaya matahari yang sampai ke udara di depan benda (diisi pass yang punya shadow map)
float gSunVis = 1.0;

// ---- Kabut permukaan (mist): lapisan eksponensial di atas laut. Rumus yang SAMA untuk langit dan benda, jadi menyatu -----
#define MIST_DENSITY 0.0              // 1/m di permukaan laut (0 = mati, langit persis HTML)
#define MIST_HEIGHT 480.0             // tinggi skala (m); 24 m = 1 blok
#define MIST_MAXDIST 8000.0           // panjang jalur terjauh (m), dipakai langit di horizon
#define MIST_RAIN 2.5                 // pengali tambahan saat hujan penuh

vec2 atmMistPath(vec3 rd, float d, float camAlt) {   // x = transmitansi, y = panjang jalur
    float h0 = max(camAlt, 0.0);
    d = min(d, MIST_MAXDIST);
    if (rd.y < -1e-4) d = min(d, h0 / -rd.y);
    float k = clamp(rd.y * d / MIST_HEIGHT, -20.0, 20.0);
    float f = abs(k) < 1e-3 ? 1.0 - 0.5 * k : (1.0 - exp(-k)) / k;
    float tau = MIST_DENSITY * (1.0 + MIST_RAIN * gWet) * d * exp(-h0 / MIST_HEIGHT) * f;
    return vec2(exp(-tau), d);
}

float atmHG(float mu, float g) { return (1.0 - g * g) / (4.0 * PI * pow(max(1.0 + g * g - 2.0 * g * mu, 1e-4), 1.5)); }

// cahaya yang dihamburkan tetes kabut: matahari / bulan (lobus maju + sedikit balik) + cahaya langit
vec3 atmMistLight(vec3 rd, vec3 sd, float camAlt, float vis) {
    float mu = dot(rd, sd);
    float phase = 0.7 * atmHG(mu, 0.6) + 0.3 * atmHG(mu, -0.2);
    return 10.0 * atmSunT(max(camAlt, 1.0) * 0.001, sd.y) * phase * vis * (1.0 - 0.9 * gWet) + skyIrradiance(sd) / PI;
}

vec3 atmMist(vec3 color, vec3 rd, float d, float camAlt, float vis) {
    float T = atmMistPath(rd, d, camAlt).x;
    if (T > 0.999) return color;
    vec3 L = sunFade(gLig) * atmMistLight(rd, gLig, camAlt, vis);
    float m = moonWeight(gLig);
    if (m > 0.0) L += m * atmMistLight(rd, -gLig, camAlt, 1.0) + ATM_AIRGLOW;
    return mix(atmRainFog(L, gWet), color, T);
}

// ---- Kabut hujan jarak dekat ----
float gRainFogOpen = 1.0;   // 0 = permukaan tertutup atap / gua (diisi pass akhir dari skylight)
// SATU warna untuk kabut dan langit hujan (menurut arah): benda jauh larut persis ke langit di belakangnya
vec3 rainFogColor(vec3 rd) {
    float k = mix(RAIN_HORIZON_LIGHT, RAIN_ZENITH_LIGHT, smoothstep(0.0, 0.6, rd.y));
    return rainTint() * (luminance(skyIrradiance(gLig)) * INV_PI * SKY_BRIGHT * k) + ATM_AIRGLOW;
}
float rainFogAmount(float dist) {
    float d = max(dist - RAIN_NEAR_FOG_START, 0.0);
    float f = 1.0 - exp(-d * RAIN_NEAR_FOG_DENSITY);   // dikuadratkan: dekat tetap jernih
    return min(f * f, RAIN_NEAR_FOG_MAX) * gRainFogOpen;
}
float rainSkyCover(vec3 rd) { return gWet * 0.85 * (1.0 - RAIN_CLOUD_DETAIL * smoothstep(0.10, 0.55, rd.y)); }

// ---- Kabut benda: integral hamburan tunggal tanpa march (fix 211) ----------------------------------------------------
// 1. Optical depth bentuk tertutup: kepadatan exp(-h/H) pada ketinggian yang berubah linear sepanjang sinar.
// 2. Hamburan: kuadratur Gauss dalam ruang transmitansi (titik mengikuti letak cahaya benar-benar dihamburkan).
// 3. Bobot dinormalkan sehingga total hamburan = Ta - Tb (kekekalan energi).
float gAerSd = 0.0;   // dot(arah pandang, matahari)
#define AER_BR vec3(36.888, 85.86, 210.516)
#define AER_BO vec3(4.134, 11.96316, 0.5406)

struct AerRay { float h0, mu, fogExt, fogH, own, ownKm; bool moon; };
struct AerSum { vec3 R, M, F, A, mR, mM, mF, mA; };

float aerHeight(AerRay a, float t) {   // ketinggian di planet bulat; bentuk ini stabil di presisi float
    float r = 6360.0 + a.h0, n = t * (2.0 * r * a.mu + t);
    return a.h0 + n / (sqrt(max(r * r + n, 0.0)) + r);
}
// rata-rata exp(-max(h, 0) / H) untuk h linear dari h0 ke h1
float aerMean(float h0, float h1, float H) {
    if (abs(h1 - h0) < 1e-3) return exp(-max(0.5 * (h0 + h1), 0.0) / H);
    float g0 = h0 < 0.0 ? h0 : H * (1.0 - exp(-h0 / H));
    float g1 = h1 < 0.0 ? h1 : H * (1.0 - exp(-h1 / H));
    return (g1 - g0) / (h1 - h0);
}
vec3 aerTau(AerRay a, float t) {
    float h = aerHeight(a, t), k = min(t, a.ownKm);
    float tR = t * aerMean(a.h0, h, 8.0);
    float tM = t * aerMean(a.h0, h, 1.836) * MIE_HAZE;
    float tF = a.fogExt * (t * aerMean(a.h0, h, a.fogH) - a.own * k * aerMean(a.h0, aerHeight(a, k), a.fogH));
    float dO = max(0.0, 1.0 - abs(aerHeight(a, 0.5 * t) - 25.0) / 15.0);
    return (AER_BR * tR + vec3(146.916 * tM) + AER_BO * (t * dO)) / 6360.0 + vec3(tF);
}
void aerPoint(AerRay a, float t, float weight, float fogKeep, inout AerSum s, inout vec3 got) {
    float h = aerHeight(a, t), hc = max(h, 0.0);
    float dR = exp(-hc / 8.0), dM = exp(-hc / 1.836) * MIE_HAZE, dO = max(0.0, 1.0 - abs(hc - 25.0) / 15.0);
    float dF = a.fogExt * exp(-hc / a.fogH) * fogKeep;
    vec3 v = exp(-aerTau(a, t)) * weight;
    got += v * ((AER_BR * dR + vec3(146.916 * dM) + AER_BO * dO) / 6360.0 + vec3(dF));
    float r = 6360.0 + h;
    float muL = ((6360.0 + a.h0) * gLig.y + t * gAerSd) / r;   // cosinus matahari terhadap zenit di titik ini
    vec3 vs = v * atmSunT(hc, muL);
    s.R += vs * dR; s.M += vs * dM; s.F += vs * dF; s.A += v * dF;
    if (a.moon) {
        vec3 vm = v * atmSunT(hc, -muL);
        s.mR += vm * dR; s.mM += vm * dM; s.mF += vm * dF; s.mA += v * dF;
    }
}
// satu ruas [t0, t1] tanpa lompatan kepadatan; two = 2 titik Gauss, selain itu 1 titik
void aerSegment(AerRay a, float t0, float t1, float fogKeep, bool two, inout AerSum total) {
    vec3 tau0 = aerTau(a, t0), dTau = max(aerTau(a, t1) - tau0, vec3(0.0));
    float sig = max(dTau.g / max(t1 - t0, 1e-6), 1e-4);
    float q = 1.0 - exp(-sig * (t1 - t0));
    AerSum s = AerSum(vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0));
    vec3 got = vec3(0.0);
    float u = q * (two ? 0.2113249 : 0.5);
    aerPoint(a, t0 - log(1.0 - u) / sig, (two ? 0.5 : 1.0) * q / (sig * (1.0 - u)), fogKeep, s, got);
    if (two) {
        u = q * 0.7886751;
        aerPoint(a, t0 - log(1.0 - u) / sig, 0.5 * q / (sig * (1.0 - u)), fogKeep, s, got);
    }
    vec3 k = exp(-tau0) * (vec3(1.0) - exp(-dTau)) / max(got, vec3(1e-9));
    total.R += s.R * k; total.M += s.M * k; total.F += s.F * k; total.A += s.A * k;
    total.mR += s.mR * k; total.mM += s.mM * k; total.mF += s.mF * k; total.mA += s.mA * k;
}
// cahaya terhambur dari satu sumber (matahari / bulan): fase sama dengan atmosMarch
vec3 aerLight(vec3 rd, vec3 sd, float d, vec3 sR, vec3 sM, vec3 sF, vec3 sA) {
    float mu = atmGeoMu(dot(dot(gPhaseRd, gPhaseRd) > 0.5 ? gPhaseRd : rd, sd), d), g2 = 0.9076 * 0.9076;
    float pR = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    float pM = (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * 0.9076 * mu, 1.5));
    float pF = (1.0 - FOG_G * FOG_G) / (4.0 * PI * pow(1.0 + FOG_G * FOG_G - 2.0 * FOG_G * mu, 1.5));
    return 10.0 * (sR * AER_BR * pR + sM * 133.56 * pM) / 6360.0
        + 10.0 * sF * pF * (1.0 - 0.9 * gWet) + sA * skyIrradiance(sd) / (2.0 * PI);
}

// permukaan sejauh `dist` blok, dilihat ke arah rd
vec3 atmAerial(vec3 color, vec3 rd, float dist) {
    float h = max(gCamAlt, 1.0) * 0.001, d = dist * BLOCK_METERS * 0.001;
    float mw = moonWeight(gLig);
    AerRay a = AerRay(h, rd.y, (FOG_EXT_BASE * hazeTime() + FOG_EXT_RAIN * gWet) * 1000.0, fogHeightM() * 0.001,
        gHazeOwn, gHazeOwn > 0.0 ? gHazeOwnKm : 0.0, mw > 0.0);
    gAerSd = dot(rd, gLig);
    AerSum s = AerSum(vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec3(0.0));
    // kabut di dalam jangkauan froxel milik froxel: sinar dipotong di sana (kepadatan melompat)
    if (a.own > 0.0 && a.ownKm < d) {
        aerSegment(a, 0.0, a.ownKm, 1.0 - a.own, false, s);
        aerSegment(a, a.ownKm, d, 1.0, true, s);
    } else {
        aerSegment(a, 0.0, d, 1.0 - a.own, true, s);
    }
    vec3 T = exp(-aerTau(a, d));
    vec3 S = gSunVis * aerLight(rd, gLig, d, s.R, s.M, s.F, s.A);
    if (a.moon) S += mw * ATM_MOON_TINT * aerLight(rd, -gLig, d, s.mR, s.mM, s.mF, s.mA);
    S += ATM_AIRGLOW * exp(-h / 20.0) * (vec3(1.0) - T);
    S = coldAir(S, rd.y);   // fix 287
    vec3 res = atmMist(color * T + atmRainFog(S, gWet) * SKY_BRIGHT, rd, dist * BLOCK_METERS, gCamAlt, gSunVis);
    // hujan: kabut atmosfer (lebih terang dari langit) DIGANTI kabut hujan, tidak ditumpuk
    return gWet > 0.0 ? mix(res, mix(color, rainFogColor(rd), rainFogAmount(dist)), gWet) : res;
}

// 0 -> 1 di tepi jarak render: benda dilebur ke langit / laut virtual, supaya ujung chunk tidak terpotong
#define EDGE_FADE_START 0.78
#define EDGE_FADE_END 0.96
float atmEdge(vec3 relPos, float renderDist) {
    if (renderDist < 16.0) return 0.0;
    return smoothstep(EDGE_FADE_START, EDGE_FADE_END, length(relPos.xz) / renderDist);
}

#endif
