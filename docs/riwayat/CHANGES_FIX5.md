# Fix 5
- Awan menghalangi volumetric rays: haze / shaft dikali transmitansi awan per piksel (VOL_CLOUD_VIEW_MIN), dan CLOUD_RAY_BLOCK 0.5 -> 0.9.
- NaN / titik cyan di specular: pantulan puncak matahari meluap di buffer HDR. hdrLimit() di preExposeLighting (HDR_MAX) dan pantulan langit (HDR_REFL_MAX).
- Vol rays matahari muncul perlahan (VOL_SUN_FADE_*), vol rays bulan hanya saat malam dalam (VOL_MOON_FADE_*).
- Dua warna: putih di sekitar matahari (VOL_SUN_WHITE, VOL_SUN_CONE_*), haze tetap seperti sebelumnya.
- Kecepatan caustic = water wave (CAUSTIC_SPEED_A/B x WAVE_SPEED, jam yang sama). WAVE_SPEED pindah ke water_common.glsl.

# Fix 6
- Titik biru/cyan pada emas: campuran pantulan cermin per channel diganti bobot skalar + tint; highlight matahari/bulan dipertahankan.
- Kedalaman air dari sky light (WATER_SKY_BLOCKS), bukan y=62.9: fog dalam air sama dari atas dan dari bawah, di ketinggian berapa pun.
- Scattering air dinaikkan agar lebih foggy.

# Fix 7
- Air: absorpsi diturunkan, cahaya medium dinaikkan (sama untuk dari luar dan dari dalam air).
- Malam lebih gelap: EXPOSURE_MAX 1.5, cahaya bulan dan ambient malam diturunkan.
- Lightmap menyala di malam / gua: BLOCK_GLOW, BLOCK_GLOW_CORE, emissive 2.5.

# Fix 8
- Dari luar air: piksel tanpa dasar di dalam badan air memakai warna medium air, bukan langit.
- CAUSTIC_INTENSITY 0.6.

# Fix 9
- Refraksi dari luar air diperkuat (REFRACT_STRENGTH 2.5, REFRACT_MIN_THICK 1.5, maks 8), REFRACT_DEBUG.

# Fix 10
- Deteksi air dangkal: `waterBedDepthAt` = hanya piksel di dalam mask badan air, kedalaman minimal `WATER_MIN_DEPTH` (1 blok). Sebelumnya air dangkal (sky light hampir tidak turun) gagal lolos `bedDepth > 0.05`, jadi efek hanya muncul di area dalam yang kecil.
- Refraksi lebih halus: `REFRACT_STRENGTH` 2.5 -> 1.1, `REFRACT_MAX_THICK` 6, gelombang refraksi hanya lapisan besar (`REFRACT_SOFT`) dan lebih pelan (`REFRACT_TIME`), `waveNormalSoft` di water_waves.glsl.
- Tepi air: titik bias yang jatuh di luar air dicoba lagi dengan offset 0.5x dan 0.25x (tidak lagi dibatalkan keras), dan ditolak bila jaraknya terlalu beda.
