# Fix 131: haze satu medium (langit + kabut + berkas), berkas = bayangan di haze, berkas air dari koefisien fog air

Dikompilasi dengan Lazurite + albite (build.py android, penuh): semua material lolos. Belum diuji di game.

## 1. Haze permanen, satu medium untuk semuanya (`atmosphere.glsl`)
`FOG_EXT_BASE` 0.00018 /m (jarak pandang ~22 km) ditambahkan ke lapisan tetes air yang sudah ada di `atmosMarch`.
Karena langit, kabut benda, pantulan langit, dan berkas cahaya memakai integral yang sama, semuanya berubah bersama:
horizon sedikit lebih putih, kabut jauh sedikit lebih terlihat. `FOG_EXT_BASE 0` = persis seperti fix 130 (HTML).

## 2. Volumetric fog terlihat (`volumetric_rays.glsl`, `deferred_mixed_resolution.glsl`)
Dulu: haze buatan `VOL_DENSITY` (22x lebih pekat daripada Mie atmosfer) ditambahkan di atas kabut, dan tidak ada di langit.
Sekarang: berkas = -(hamburan haze yang hilang di tempat teduh). Kepekatan = `FOG_EXT_BASE` * `exp(-tinggi/FOG_HEIGHT)`,
fase = HG `FOG_G` (sama dengan `pF`), warna = 10 * sunT * sunFade (sama dengan kabut). Tanpa bayangan hasilnya 0.
- `VOL_ON_SKY 1`: berkas terlihat di langit (pohon memotong haze langit), hanya mengurangi, tidak menambah warna.
- `gSunVis` tidak lagi meredam seluruh kabut dengan visibilitas shadow map; kabut hanya mengikuti transmitansi awan.
- Tanpa sampler baru. `VOL_CLUMP 0` (haze seragam). Kalau berkas masih lemah: naikkan `FOG_EXT_BASE` (mis. 0.0004).

## 3. Berkas bawah air (`water_light.glsl`, `water.glsl`)
`waterRays` sekarang = penyimpangan dari `waterInscatter`: integran yang sama (koefisien hamburan, Kd, ekstingsi, kedalaman),
teduh -> negatif, caustic memfokus -> lebih terang (rata-rata pola = 1). Warna identik dengan fog air.
`waterSunSource()` baru di `water.glsl`. `waterRays` mendapat parameter `z0` (kedalaman titik awal).
