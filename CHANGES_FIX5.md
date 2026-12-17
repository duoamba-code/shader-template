# Fix 5
- Awan menghalangi volumetric rays: haze / shaft dikali transmitansi awan per piksel (VOL_CLOUD_VIEW_MIN), dan CLOUD_RAY_BLOCK 0.5 -> 0.9.
- NaN / titik cyan di specular: pantulan puncak matahari meluap di buffer HDR. hdrLimit() di preExposeLighting (HDR_MAX) dan pantulan langit (HDR_REFL_MAX).
- Vol rays matahari muncul perlahan (VOL_SUN_FADE_*), vol rays bulan hanya saat malam dalam (VOL_MOON_FADE_*).
- Dua warna: putih di sekitar matahari (VOL_SUN_WHITE, VOL_SUN_CONE_*), haze tetap seperti sebelumnya.
- Kecepatan caustic = water wave (CAUSTIC_SPEED_A/B x WAVE_SPEED, jam yang sama). WAVE_SPEED pindah ke water_common.glsl.
