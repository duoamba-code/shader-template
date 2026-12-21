# Fix 90 — di atas fix 89 (belum dikompilasi): warna fog, gelombang, kaustik, refleksi langit / awan dari shader sebelumnya (fix 82)

Dipasang dari shader sebelumnya (w75 / fix82) ke struktur fix 89; Mirai tetap untuk semua yang lain (alpha, Snell, WaterDepth, medium tunggal).

1. Warna fog (`lib/water.glsl`): `waterFogColor(dir)` = SEUS (hue 0.05 / 0.8 / 1.0, gelap ke bawah `UW_FOG_DOWN_MIN`, cahaya mata `CameraLightIntensity.y` (min `UW_EYE_MIN`),
   biru gelap makin dalam, kilau menuju matahari). `waterFog(color, d, dir)`, `applyAerial`, `calcAerialColor`, `calcSkyOrFogColor`, pass akhir dan pass air memakai arah sinar.
   Jumlah fog tetap Mirai (`waterTransmittance`). `waterFogColor()` tanpa argumen = arah mendatar.
2. Gelombang: `lib/water_classic.glsl` (4 normal map atlas, `waveNormal`), dipakai `water_prepass.glsl` menggantikan `calcWaterNormal`; datar dengan jarak (`WAVE_FADE_START/END`).
   Ruang tangent: (n.x, n.z, n.y) -- kalau gelombang terlihat terbalik / miring, tukar tanda / sumbu di baris `waterNormal`.
3. Kaustik: `waterCaustic` (Gerstner, rata-rata 1) menggantikan `calcCaustic * PI` di lighting prepass dan `calcCausticN` di shafts (`water_light.glsl`).
   Memudar dengan jarak (`length(worldPos) * 0.0015`), kontras `CAUSTIC_CONTRAST`.
4. Refleksi langit + awan: `deferred_water.glsl` dari atas: normal gelombang prepass, Schlick `WATER_F0`, `calcAerialColor(R)` + `applyClouds(... CLOUD_REFL_STEPS ...)`,
   hanya kalau terbuka ke langit (sky light) dan sinar pantul ke atas. `deferred_indirect_specular.glsl`: refleksi permukaan air dari atas dimatikan (`INDIRECT_WATER_ABOVE 0`) supaya langit tidak dobel;
   dari bawah tetap SSR Mirai. SSR dari atas ke air mati (urusan nanti).

## Koreksi (fix 91)
- SSR dari atas ke air kembali seperti fix 89 (`INDIRECT_WATER_ABOVE 1`): sky probe + SSR Mirai lewat DeferredIndirectSpecular. Pass air tidak lagi menambah langit; hanya LAPISAN AWAN shader sebelumnya
  (bagian positif `awan - langit`, karena probe tidak punya awan) supaya langit tidak dobel.
- Refraksi + blur kembali (deferred_mixed_resolution.glsl, kode fix 82): dasar air dari luar, sinar dibelokkan di permukaan NYATA (WaterDepth) oleh kemiringan gelombang
  (`waveNormalSoft`, lambat `REFRACT_TIME`), warna dibaca di titik jatuhnya dengan aberasi kromatik SEUS (`REFRACT_ABERR`) dan blur yang tumbuh dengan jalur air (`REFRACT_BLUR`, `REFRACT_BLUR_DENSITY`).
  Hanya WaterDepth + SceneDepth, tanpa tinggi air / arah y. Pass air dan WaterExtinction tetap memakai jalur lurus.

## Fix 92
- Error kompilasi DeferredWater: `WATER_F0` sudah didefinisikan di lib/common.glsl (vec3(0.14)); makro Fresnel permukaan saya diganti nama `WATER_SURF_F0`.
