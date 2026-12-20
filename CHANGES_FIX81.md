# Fix 81

Belum dikompilasi. Dikerjakan di atas fix 80.

## 1. Langit di Snell window berwarna fog bawah air (penyebab nyata)
`calcSkyOrFogColor()` mengembalikan WARNA FOG AIR kapan pun kamera di bawah air. Cabang window memanggilnya dan mengklaim "langit asli": hasilnya langit window = warna fog biru,
lalu awan ditempel di atasnya. Sekarang `calcOpenSkyColor()` (atmosfer + matahari / bulan seperti dilihat dari atas air; `gUw` dipaksa 0 di dalamnya).

## 2. Piksel udara (di luar mask) masih memakai cabang bawah air
`fog.glsl`: `calcFogAmount`, `calcAerialColor`, `calcSkyOrFogColor` hanya mengecek `isUnderwaterFog()`, jadi `g_airOnly` (piksel di luar badan air) hanya mengubah satu cabang di `applyAerial`,
sedangkan jumlah fog di dalamnya tetap fog AIR. Semua tiga fungsi sekarang `isUnderwaterFog() && !g_airOnly`. Scene di luar mask = scene biasa, di dalam mask = bawah air penuh.

## 3. Garis putus-putus gelap di horizon bawah air
Dari bawah, udara hanya terlihat di dalam kerucut Snell (sudut kritis 48.6 derajat dari vertikal, cos = 0.66). Sinar yang lebih datar dari itu pasti air (total internal reflection).
`UW_DRY_MIN_Y` 0.08 -> 0.50 (kerucut + margin gelombang). Mask yang bising di dasar laut jauh / horizon tidak bisa lagi mengubah potongan air menjadi "udara".
Sinar yang tidak kena apa-apa di bawah kerucut = warna fog yang sama dengan geometri jauh (tidak diubah).

## 4. Vol rays tembus langit di bawah air
Shafts di piksel window dibatasi sampai permukaan (`leg` = jarak kamera -> permukaan dari WaterDepth, kalau tidak ada dari tinggi adaptif), bukan 24 blok tetap ke langit.

## 5. Gelombang Snell mengikuti ketinggian pemain
Bidang lookup gelombang = tinggi permukaan adaptif; prior-nya `kamera + 3 blok` dengan bobot 0.6, jadi tanpa bukti yang cukup bidangnya naik-turun bersama pemain.
`UW_PRIOR_WEIGHT` 0.6 -> 0.03: bidang ditentukan oleh bukti dunia (WaterDepth / dasar air + sky light), tetap di tempatnya saat pemain bergerak.

## 6. Tepi air (garis air) berubah-ubah saat bergerak
`waterDepthValid` membandingkan `wd <= sceneDepth + 3e-5` dalam satuan depth buffer (tidak linier): dekat kamera itu hanya ~0.01 blok, sehingga jitter TAA membalik tes di sepanjang garis air / tepi tebing (potongan "coak").
Toleransi depth `WATER_DEPTH_TOL` 1.2e-3 (hanya penyaring kasar), dan tes yang tepat di satuan dunia: `WATER_SURF_TOL_ABS` 0.05 blok + `WATER_SURF_TOL_REL` 0.4% jarak (dulu 0.01 tetap).

## Tidak dikerjakan di versi ini
Baked caustic dan baked atmosphere (LUT) dari permintaan sebelumnya belum ada di fix 80 maupun di sini.
