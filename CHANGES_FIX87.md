# Fix 87 (di atas fix 86): tanpa tebakan tinggi permukaan, Snell window menempel ke permukaan, SSR kembali

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## 1. Tebakan tinggi permukaan dibuang (`lib/water_surface_y.glsl`)
`uwEstimateSurfaceY()` / `g_uwSurfY` (6 tap layar -> satu "tinggi air") dihapus. Itu penyebab garis yang mengikuti player: bidang jendela Snell, titik asal cermin, dan batas langit bawah air
ikut bergeser saat tap berganti. `UW_WAVE_PLANE_Y*`, `UW_SURFACE_DROP_W`, `UW_WATERLINE_SEARCH` (tebakan garis air dari sky light) ikut mati.
Di bawah air tidak ada lagi yang butuh tinggi: fog dan langit hanya fungsi jarak + arah pandang.

## 2. Snell window menempel ke permukaan (`UW_SNELL_REAL_SURFACE 1`)
Gelombang jendela dicari di titik permukaan ASLI (WaterDepth, tetap di dunia, tidak ikut naik/turun player) bila valid; kalau tidak ada, titik yang hanya bergantung arah pandang
(`UW_SNELL_FIXED_DEPTH`). Pass akhir dan pass air memakai kondisi yang sama.

## 3. Langit bawah air menyatu dengan fog
- Jendela dimulai di `viewDir.y > UW_WINDOW_MIN_Y (0.0)`, bukan 0.03.
- Cermin dari bawah: warna "meleset" = `waterFogColor(viewDir)` (fog arah yang sama dengan langit dan terrain jauh di sampingnya), bukan fog arah pantulan (lebih gelap).
- Bobot cermin dan riak dikali `horizonK = smoothstep(0, 0.08, viewDir.y)`: di horizon cermin = fog, tidak ada garis.
- Kedalaman hit cermin dari sky light pixel hit, bukan dari tinggi permukaan tebakan. Blur bawah air hanya untuk piksel air.

## 4. SSR air kembali
Penyebab: fix 86 menyerahkan piksel tanpa texel WaterDepth (fallback) ke pass air, yang hanya punya cermin langit tanpa SSR. Sekarang `outsideSurfaceOverBed()` (satu fungsi, dipakai kedua pass)
memberi bidang di atas pixel dasar (dasar + kedalaman sky light, harus di depan dasar sepanjang ray, tanpa tinggi kamera) dan PASS AKHIR menggambar cermin SSR + langit + awan untuk semuanya.
Pass air: `finalMirrors = wdOk || seaFallback`, jadi tetap satu cermin per piksel.
