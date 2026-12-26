// fix 207: kabut dekat tanah. Dipakai kabut jarak (atmosphere.glsl) DAN froxel (populate_volume.glsl), jadi kepadatannya selalu sama.
#ifndef HAZE_INCLUDED
#define HAZE_INCLUDED
#define BLOCK_METERS 24.0
// ---- fix 213: kontrol haze (semua angka kabut cerah diatur di sini) ----
#define FOG_EXT_BASE 0.00007          // haze siang cerah (1/m). Sebelumnya 0.00018. Naik = lebih berkabut
#define HAZE_MORNING 1.2              // tambahan saat matahari rendah di timur (pagi: 1 + 1.2 = 2.2x)
#define HAZE_EVENING 0.5              // tambahan saat matahari rendah di barat (sore: 1.5x)
#define HAZE_NIGHT 0.3                // tambahan malam (1.3x)
#define HAZE_SKY_SHARE 0.25           // porsi haze cerah yang ikut mewarnai LANGIT (1 = seperti dulu)
#define HAZE_SHADE_AMBIENT 0.35       // sisa cahaya ambient kabut volumetrik di tempat teduh (1 = seperti dulu)
#define FOG_HEIGHT 600.0              // tinggi skala kabut hujan (m)
#define SEA_LEVEL_Y 62.0
#endif
