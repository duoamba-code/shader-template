# Fix 72: air jauh tidak menampilkan dasar air, pakai ekstingsi Mirai (bukan fade ke warna air)

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## Penyebab
Mirai (`water_extinction.glsl`, pass `WaterExtinction`) mengalikan scene di bawah air dengan `exp(-WATER_EXTINCTION_COEFFICIENTS * jarak(permukaan air, dasar))`,
`WATER_EXTINCTION_COEFFICIENTS = (0.85, 0.28, 0.2)` per blok, jarak lurus sepanjang ray pandang. Di pack ini pass itu sengaja `vec4(1.0)` (mati) dan medium sendiri
(`WATER_SIGMA_T` = 0.115 / 0.067 / 0.07) 3 sampai 7 kali lebih bening. Pada sudut landai jalur itu 10 sampai 20 blok: Mirai menyisakan ~2% (hilang), pack masih ~25%.

## Perbaikan (`deferred_mixed_resolution.glsl`, cabang `seeThrough`)
Warna dasar dikalikan tambahan `exp(-max(Mirai - WATER_SIGMA_T, 0) * jalur)` sebelum `applyWaterFog`. `applyWaterFog` sendiri masih mengalikan `exp(-WATER_SIGMA_T * jalur)`,
jadi transmisi total dasar = persis `exp(-WATER_EXTINCTION_COEFFICIENTS * jalur)`. In-scatter (warna badan air), mirror, Fresnel tidak berubah.
- `WATER_MIRAI_EXTINCTION 0` = mati. `WATER_EXTINCTION_SCALE` < 1 = air lebih bening (1 = Mirai).
- Fix 71 (fade ke warna air menurut jarak / sudut) dibuang.
