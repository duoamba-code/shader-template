#ifndef EXPOSURE_INCLUDED
#define EXPOSURE_INCLUDED
// dipakai tonemap dan bloom (butuh common.glsl)
#define HTML_EXPOSURE 1.32     // ex di HTML (siang = 1). Naikkan kalau gua / interior terlalu gelap
// Auto exposure (fix 154): eksposur = AE_REF_EXP * (AE_REF_LUM / luminansi)^AE_STRENGTH, dikalibrasi ke siang terang
// AE_STRENGTH: 0 = eksposur tetap, 1 = semua adegan diratakan sama terang
#define AE_ENABLED 1
#define AE_LUM_MIN 0.02
#define AE_REF_LUM 2.5         // luminansi siang terang: tampilannya sama seperti fix 153
#define AE_REF_EXP 0.10
#define AE_STRENGTH 0.90
#define AE_CENTER_WEIGHT 0.40  // porsi meter tengah layar (0 = hanya rata-rata engine, naik = lebih peka pada yang dilihat)
#define AE_OUTDOOR_DIM 0.60    // pengali eksposur saat adegan terang (luar ruangan). 1 = mati, kecil = luar makin redup
#define AE_OUTDOOR_LO 0.20     // di bawah luminansi ini tidak diredupkan (dalam ruang)
#define AE_OUTDOOR_HI 1.00     // di atas ini diredupkan penuh
#define AE_EXP_MAX 1.5         // batas supaya gua / malam tidak jadi terang
#define AE_LUM_MAX 8.0
float autoExposure(float avg) {
    if (!(avg > 0.0)) return 0.6 * HTML_EXPOSURE * AE_BIAS;   // data kosong: eksposur tetap seperti sebelumnya
    float l = clamp(avg, AE_LUM_MIN, AE_LUM_MAX);
    float e = min(AE_REF_EXP * pow(AE_REF_LUM / l, AE_STRENGTH), AE_EXP_MAX);
    e *= mix(1.0, AE_OUTDOOR_DIM, smoothstep(AE_OUTDOOR_LO, AE_OUTDOOR_HI, l));
    return e * AE_BIAS;
}

#endif
