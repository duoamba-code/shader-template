# Fix 15

Belum dikompilasi (tidak ada Lazurite di lingkungan edit). Build dulu, kalau ada error kirim lognya.

## Akar masalah utama: tinggi permukaan air
`WATER_SURFACE_Y = 62.9` (sea level vanilla). Di world dengan air di y rendah, `surfH` jatuh ke tebakan "3 blok di atas kamera".
Efeknya: Snell window memotong terrain (pilar), bidang caustic / sinar salah.
- Baru `lib/water_level.glsl`: `estimateUwSurfRel()` mengukur tinggi permukaan dari 12 tap layar (tinggi piksel + kedalaman dari sky light).
  Hasil di `gUwSurfRel` (water_common.glsl), dipakai final pass, water pass, dan volumetric rays.
- `WATER_LEVEL_MODE 0` + `WATER_SURFACE_Y` = tinggi air world kamu, kalau sea level-nya tetap (lebih stabil dari estimasi).

## Caustic hilang saat kamera di dalam air
Dasar air memakai `waterDepthAt` (sky light), yang hampir 0 di air dangkal / menengah -> `belowSurf` = 0 -> caustic mati.
Sekarang kedalaman = max(sky light, kedalaman geometris di bawah permukaan estimasi) (`uwD`, `cauPlane`).
Efek samping: redaman cahaya `waterLightAtten(uwD)` bawah air jadi lebih fisik (lebih gelap di dalam).

## Vol rays air mengikuti player
- Kecerahan tergantung ketinggian relatif kamera (`exp(p.y*K)`), sekarang kedalaman di bawah permukaan (`exp(-dSurf*K)`).
- Radial beams hanya fungsi sudut pandang (menempel di kamera): `VOL_UW_BEAMS 0.0`. Garis caustic di dalam march tetap terikat dunia.
- Permukaan pakai `gUwSurfRel`.

## Snell window
- Klasifikasi terrain di atas air: geometri (di atas permukaan estimasi) + cek sky light piksel (`terrainAbove`), jadi pilar bawah air tidak terpotong.
- Tepi window memudar mulai `SNELL_EDGE_START` (sin^2 0.78) ke sudut kritis, tidak lagi lingkaran keras.

## Matahari menembus awan
`applyClouds`: bagian sangat terang (disc + glare) diblok `trans^3` dan hanya 25% ikut fade jarak (`CLOUD_SUN_PEAK_*`).

## PBR 16x
Belum ada perubahan kode (decode MER/normal di materials.glsl terlihat benar). Diagnosa: `POM_DEBUG_SOURCE 1` di lib/materials.glsl.
Warna per blok: hijau = heightmap, biru = normal RGB, kuning = edge-normal, magenta = brightness albedo, merah = frame tile ditolak, abu = dilewati.
