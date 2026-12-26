# Fix 75: air dari luar menutup penuh (alpha penuh) sebelum tepi terrain yang termuat

Belum dikompilasi. Menggantikan fix 74 (isinya sama ditambah poin di bawah). `WATER_BED_DEBUG` = 0.

## Dari screenshot fix 73 debug
Hijau = dasar / tanaman yang dilihat tembus air (terang = jalur air pendek); magenta = air tanpa apa-apa di belakangnya. Cincin magenta di jauh adalah tepi terrain yang
termuat (jarak render): di dalamnya dasar + kelp masih tampak (gelap, ujung kelp terang), di luarnya laut terbuka. Itu yang terlihat sebagai air yang "terpotong" mengikuti geometri.

## Perbaikan
- `waterPath` = terbesar dari selisih depth, jarak lurus `kedalaman / -ray.y`, dan lantai jarak (`WATER_FAR_START`, `WATER_FAR_RATE`).
- Dasar diganti warna air terbuka (`waterOpaque`) mulai `WATER_HIDE_START` dan selesai `WATER_HIDE_END` blok, TETAPI dibatasi juga oleh jarak render:
  mulai 0.30 x dan selesai 0.65 x `FogAndDistanceControl.z` (kalau nol: fog end, minimal 96). Dasar sudah hilang sebelum tepi terrain, jadi tidak ada cincin.
- Makin dalam makin tertutup: `WATER_DEPTH_OPACITY` 0.35.
- Fallback bidang laut sampai `WATER_HORIZON_MIN`.

## Tuning
Cincin / kelp masih terlihat: turunkan `WATER_HIDE_START_FRAC` / `WATER_HIDE_END_FRAC`. Air dekat terlalu keruh: turunkan `WATER_DEPTH_OPACITY`. `WATER_FULL_ALPHA 0` = fix 72.
