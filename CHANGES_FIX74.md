# Fix 74: air jauh tidak lagi ditolak sebagai "air tembus" (pita magenta di build debug fix 73)

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## Hasil debug fix 73
Hampir semua air hijau (tembus, dasar teredam), tetapi pita air dekat horizon MAGENTA: piksel air yang tidak dianggap tembus. Di pita itu tidak ada kabut air, refraksi,
ekstingsi Mirai maupun mirror, jadi dasar (pulau, kelp) tampil telanjang. Fix 71 dan 72 tidak berpengaruh karena hanya jalan di cabang `seeThrough`.

## Penyebab (`deferred_mixed_resolution.glsl`)
1. `length(waterSurfPos) <= length(worldPos) + 0.01`: jarak yang direkonstruksi dari depth punya error blok di jarak jauh (d^2 / 2near * dz), toleransi 1 cm menolak air dangkal jauh.
2. Fallback bidang laut tidak menangkap piksel itu: syarat `ray.y < -0.01` (pita horizon tidak lolos) dan dasar harus 5 cm DI BAWAH laut (kelp / seagrass yang sampai ke permukaan gagal).

## Perbaikan
- Toleransi `0.01 + WATER_FAR_TOL * dist^2` (1 blok di 100, 4 di 200).
- Fallback: `ray.y < -WATER_HORIZON_MIN`, dasar sampai `WATER_FALLBACK_ABOVE` (0.5) blok di atas laut, permukaan tidak pernah di belakang yang dilihat.
- Jalur air = max(jalur dari jarak, kedalaman vertikal / max(-ray.y, 0.02)) (`WATER_PATH_MIN_SIN`). Tinggi dasar akurat di jauh (dy = ray.y * dDist), jadi air jauh yang landai menjadi tebal (datar).
- `WATER_BED_DEBUG` kembali 0. Set 1 untuk memeriksa: magenta seharusnya hilang.

## Soal pandangan dari bawah air
Gambar dari bawah air menunjukkan Snell window (jendela di atas kepala): dari dalam air, di dalam kerucut sekitar 48 derajat terlihat dunia di atas permukaan, di luarnya cermin total.
Itu perilaku fisik yang benar, bukan kebocoran.
