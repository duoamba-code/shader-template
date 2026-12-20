# Fix 84 (di atas fix 83)

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## 1. Sky bawah air tetap punya volumetric rays (`deferred_mixed_resolution.glsl`)
Fog sudah menyatu dengan sky bawah air, yang tersisa tinggal sinar volumetrik. Sebelumnya:
- jendela Snell (sky terbuka) dipotong `min(UW_RAY_SKY_LEN = 24, jarak ke permukaan)`, sedangkan terrain jauh memakai jarak penuh (sampai `VOL_UW_MAX_DIST`): di batas keduanya sinar putus = lubang.
- zona pantulan total (`windowTIR`, di atas jendela) tidak mendapat sinar sama sekali.
Sekarang semua piksel bawah air tanpa terrain memarch panjang yang sama dengan terrain jauh. `UW_RAY_SKY_CLAMP 1` = potong lama, `UW_RAY_IN_TIR 0` = tanpa sinar di zona TIR.
`VOL_UW_MAX_DIST` 36 -> 28 (lib/volumetric_rays.glsl), menyesuaikan fog yang lebih dekat.

## 2. Distorsi jendela Snell statis di sumbu Y (`UW_SNELL_STATIC 1`, lib/water_waves.glsl)
Lookup gelombang memakai titik tempat ray memotong permukaan: jaraknya `(permukaan - tinggi kamera) / ray.y`, jadi bergeser saat pemain naik/turun (xz sudah memakai koordinat dunia).
Sekarang `xz = ray.xz * UW_SNELL_FIXED_DEPTH / ray.y + xz dunia`: hanya bergantung pada arah pandang dan posisi horizontal.
- normal mesh dari G-buffer (`UW_SURFACE_NORMAL`) tidak dipakai lagi di jendela (itu titik mesh yang ikut tinggi pemain).
- pass air (`deferred_water.glsl`, cermin dari bawah) memakai lookup yang sama, supaya tepi kerucut dan cermin tetap cocok.
- `UW_SNELL_FIXED_DEPTH` 6.0 = skala pola (lebih besar = gelombang tampak lebih jauh / kecil). `UW_SNELL_STATIC 0` = lama.

## 3. Fog bawah air lebih dekat
`UW_FOG_DENSITY` 0.10 -> 0.17 (lib/water_medium.glsl): visibilitas 1% di ~27 blok (dulu ~46). Satu angka untuk fog, sky dan terrain.
