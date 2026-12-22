#ifndef ATMOSPHERE_INCLUDED
#define ATMOSPHERE_INCLUDED

// Atmosfer baked (bedrock_atmos_lut). Bagian tanpa tekstur: transmitansi / irradiance (sky_data.glsl)
// dan aerial perspective. Langit (butuh tekstur) ada di sky_view.glsl.

#include "common.glsl"
#include "sky_data.glsl"

#define SKY_ALTITUDE 50.0             // ketinggian kamera (m)
#define SKY_BRIGHT 1.0                // skala radiansi langit + kabut ke scene (1 = fisik, matahari = 10)
// Skala sama dengan HTML: 1 voxel = 24 m (B = 24), slider fog = 4
#define BLOCK_METERS 24.0
#define FOG_DENSITY 4.0               // pengali jarak udara; turunkan ke 1 - 2 kalau terlalu berkabut
// Lapisan kabut tetes air (terpisah dari udara), dalam 1/m
#define FOG_EXT_CLEAR 0.0             // cerah: 0 = hanya udara, seperti HTML
#define FOG_EXT_RAIN 0.00012          // hujan penuh
#define FOG_HEIGHT 600.0              // tinggi skala kabut (m)
#define FOG_G 0.75                    // hamburan maju tetes air
#define ATM_MOON_TINT vec3(1.0)

// arah matahari (y < 0 = malam), hujan 0..1, bawah air 0/1
vec3 gLig;
float gWet;
float gUw;
float gCamAlt = SKY_ALTITUDE;         // m; diisi pass yang tahu ketinggian kamera (kabut menipis di ketinggian)

#define RAIN_START 0.15       // nilai hujan di bawah ini dianggap cerah

void setupAtmosphere(vec3 sunDir, float wet, float underwater) {
    gLig = normalize(sunDir);
    gWet = smoothstep(RAIN_START, 0.95, wet);
    gUw = underwater;
}

float sunFade(vec3 s) { return smoothstep(-0.30, -0.19, s.y); }
float moonWeight(vec3 s) { return 0.024 * (1.0 - smoothstep(-0.15, 0.05, s.y)); }

// Cornette-Shanks (x 4 pi). HANYA untuk volumetric light, tidak untuk kabut jarak.
float atmPhaseMie(float g, float c, float c2) {
    float g2 = g * g;
    float d = max(1.0 + g2 - 2.0 * g * c, 1e-5);
    return 1.5 * (1.0 - g2) * (1.0 + c2) / ((2.0 + g2) * d * sqrt(d));
}

float skyColumn(float h0, float dy, float d, float H) {
    float k = clamp(dy * d / H, -20.0, 20.0);
    float f = abs(k) < 1e-3 ? 1.0 - 0.5 * k : (1.0 - exp(-k)) / k;
    return d * exp(-h0 / H) * f;
}

// Physically based fog: Beer-Lambert + hamburan tunggal, kolom kerapatan eksponensial (Rayleigh, Mie, kabut).
// T = transmitansi, hasil = cahaya terhambur. warnaAkhir = warna * T + hasil. dist dalam meter.
vec3 aerialPerspective(vec3 rd, float dist, vec3 sunDir, float camAlt, out vec3 T) {
    float h0 = max(camAlt, 0.0);
    vec3 bR = vec3(36.888, 85.86, 210.516) / 6360000.0 * skyColumn(h0, rd.y, dist, 8000.0);
    float colM = skyColumn(h0, rd.y, dist, 1836.0);
    float bMs = 133.56 / 6360000.0 * colM, bMe = 146.916 / 6360000.0 * colM;
    float bF = mix(FOG_EXT_CLEAR, FOG_EXT_RAIN, gWet) * skyColumn(h0, rd.y, dist, FOG_HEIGHT);
    vec3 tau = bR + vec3(bMe + bF);
    T = exp(-tau);
    float mu = dot(rd, sunDir);
    float pR = 3.0 / (16.0 * PI) * (1.0 + mu * mu);
    float g2 = 0.9076 * 0.9076;
    float pM = (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 1.8152 * mu, 1.5));
    float pF = (1.0 - FOG_G * FOG_G) / (4.0 * PI * pow(1.0 + FOG_G * FOG_G - 2.0 * FOG_G * mu, 1.5));
    vec3 sunE = 10.0 * skySunTrans(sunDir);
    vec3 S = sunE * (bR * pR + vec3(bMs * pM + bF * pF * (1.0 - 0.9 * gWet)));
    S += skyIrradiance(sunDir) * (bF / (2.0 * PI));   // cahaya langit ke tetes kabut
    return S * (1.0 - T) / max(tau, vec3(1e-7));
}

// permukaan sejauh `dist` blok, dilihat ke arah rd
vec3 atmAerial(vec3 color, vec3 rd, float dist) {
    float d = dist * BLOCK_METERS * FOG_DENSITY;
    vec3 T;
    vec3 S = sunFade(gLig) * aerialPerspective(rd, d, gLig, gCamAlt, T);
    float m = moonWeight(gLig);
    if (m > 0.0) {
        vec3 Tm;
        S += m * aerialPerspective(rd, d, -gLig, gCamAlt, Tm);
    }
    S = mix(S, vec3(luminance(S)) * 0.7, gWet);
    return color * T + S * SKY_BRIGHT;
}

#endif
