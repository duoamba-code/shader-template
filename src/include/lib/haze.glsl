// fix 207: kabut dekat tanah. Dipakai kabut jarak (atmosphere.glsl) DAN froxel (populate_volume.glsl), jadi kepadatannya selalu sama.
#ifndef HAZE_INCLUDED
#define HAZE_INCLUDED
#define BLOCK_METERS 24.0
// ---- fix 213: kontrol haze (semua angka kabut cerah diatur di sini) ----
#define FOG_EXT_BASE 0.00002          // fix 282: haze abu cerah ditipiskan supaya biru Rayleigh kelihatan (sebelumnya 0.00007)
#define HAZE_MORNING 1.2              // tambahan saat matahari rendah di timur (pagi: 1 + 1.2 = 2.2x)
#define HAZE_EVENING 0.5              // tambahan saat matahari rendah di barat (sore: 1.5x)
#define HAZE_NIGHT 0.3                // tambahan malam (1.3x)
#define HAZE_SKY_SHARE 1.0            // fix 282: langit dan benda memakai haze yang SAMA, jadi menyatu (sebelumnya 0.25)
#define HAZE_SHADE_AMBIENT 0.35       // sisa cahaya ambient kabut volumetrik di tempat teduh (1 = seperti dulu)
#define FOG_HEIGHT 600.0              // tinggi skala kabut hujan (m)
#define SEA_LEVEL_Y 62.0

// ---- fix 283: lapisan aerosol (Mie) dekat tanah, satuan BLOK. Satu medium untuk froxel, benda jauh, langit, dan air ----
// Beer-Lambert T = exp(-tau); beta(y) = beta0 * exp(-(y - dasar) / H)
#define AER_BETA_NOON 0.0010     // ekstingsi siang (1/blok)
#define AER_BETA_LOW 0.0032      // matahari rendah: inversi, udara lebih pekat
#define AER_H_NOON 64.0          // tinggi skala (blok): siang teraduk naik
#define AER_H_LOW 32.0
#define AER_BASE_Y (SEA_LEVEL_Y + 14.0)
#define AER_MAX_DIST 600.0       // panjang sinar terjauh (blok)
float aerLow(float sunY) { return 1.0 - smoothstep(0.05, 0.5, abs(sunY)); }
float aerH(float sunY) { return mix(AER_H_NOON, AER_H_LOW, aerLow(sunY)); }
float aerBeta(float y, float sunY) {
    return mix(AER_BETA_NOON, AER_BETA_LOW, aerLow(sunY)) * exp(-max(y - AER_BASE_Y, 0.0) / aerH(sunY));
}
// transmitansi matahari menembus lapisan sampai ketinggian y (tau = beta * H / sin elevasi)
float aerSunSelf(float y, float sunY) { return exp(-aerBeta(y, sunY) * aerH(sunY) / max(abs(sunY), 0.15)); }
#endif
