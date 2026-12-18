# Fix 22 — permukaan air punya depth sendiri

Build pertama gagal: `s_WaterDepth_REG` tidak dikenal, karena buffer hanya ditambahkan di `src/vanilla` (bukan sumber materialnya). Sudah dipindah. Belum dikompilasi ulang.

- Engine punya buffer `WaterDepth` (kedalaman PERMUKAAN air, dipakai pass `WaterExtinction`). Dulu ia pernah ditambahkan ke material
  di slot 8 dan 9, yang sudah dipakai `ScatteringBuffer` / `ShadowCascades` (itu sebabnya magenta, lalu dibuang). Sekarang dipasang di slot kosong:
  `DeferredWater` slot 8, `SurfaceRadiance` slot 10 (`src/materials/<Nama>/material.json` + `buffers/WaterDepth.json`; `src/vanilla` tidak dipakai untuk ini).
- `deferred_water.glsl`: posisi piksel air = titik permukaan dari `WaterDepth`, bukan lagi perpotongan dengan bidang laut `WATER_SURFACE_Y`.
  Laut, kolam gua, danau gunung, dan air terjun diukur di tempatnya masing-masing. Dari bawah air, trace cermin mulai dari permukaan asli,
  jadi pembatas `alpha *= UW_TERRAIN_MIRROR * confidence` hanya dipakai di fallback.
- `deferred_mixed_resolution.glsl`: bidang caustic (`cauPlane`) dan bidang lookup gelombang Snell window memakai tinggi permukaan per piksel.
- `WATER_SURFACE_Y` tinggal fallback bila `WaterDepth` tidak valid di piksel itu (`waterDepthValid`, water_common.glsl). `WATER_DEPTH_ENABLED 0` mematikan semuanya.
- `WATER_DEBUG 3`: R = WaterDepth valid, G = fallback bidang laut dipakai. Air harus merah (bukan kuning/hijau) di mana-mana.
- Belum diubah: sinar volumetrik bawah air (`lib/volumetric_rays.glsl`) masih memakai `WATER_SURFACE_Y` untuk lookup caustic di dalam march.

## Tambahan (screenshot: daratan di atas air tampak berkabut seperti di dalam air)
- Kamera bawah air + `WaterDepth` valid: terrain DI BELAKANG permukaan (pulau, tebing di atas air) tidak lagi memakai fog / redaman / caustic air
  pada seluruh jarak; hanya jalur kamera -> permukaan yang diberi fog air (`uwThroughSurface`, `UW_THROUGH_MARGIN`).
- Jalur air Snell window = jarak asli ke permukaan (`surfDist`), bukan `UW_WINDOW_PATH` nominal. Sinar volumetrik berhenti di permukaan.
- `UW_SURF_DEBUG 1` (pass akhir): hijau = terrain terlihat lewat permukaan, merah = window dengan permukaan asli, biru = window jalur nominal (WaterDepth tidak valid).

## Refraksi daratan di atas air dari bawah (screenshot: bentuk blok asli tertinggal, hanya bagian atas bangunan kena Snell window)
- Sebelumnya piksel langit dibelokkan lewat ray refraksi, tapi piksel terrain di atas air digambar lurus apa adanya -> bentuk asli tertinggal
  ("hantu" blok) dan hanya tekstur yang terlihat bergeser. Sekarang terrain di belakang permukaan (`uwThroughSurface`) ikut jalur window:
  ray dibelokkan di permukaan asli (titik + normal gelombang), hit dicari lewat march layar, jadi GEOMETRINYA ikut bergeser. `UW_REFRACT_ABOVE 0` mematikan.
- Penentuan "kering" di march memakai tinggi permukaan asli (`surfYAbs`), bukan tebakan sky light, bila `WaterDepth` valid.
- Bagian bangunan di bawah garis air tetap terlihat di dalam air (berkabut): itu benar secara fisik, ada patahan di garis air.

## Waterline per dinding (screenshot: hanya puncak bangunan jernih, bagian di atas blok batas air masih berkabut)
Dugaan: `WaterDepth` tidak berisi permukaan yang dilihat dari BAWAH, jadi `wdOk` salah di sana dan jalur terefraksi tidak jalan.
- `UW_WATERLINE_SEARCH 1`: piksel terrain yang kering (sky light penuh, `UW_DRY_STRICT`) dilihat dari bawah air ditelusuri ke bawah di dinding yang sama
  (6 langkah world-space + 3 bisection) sampai piksel pertama yang basah. Itu waterline dinding / pantai itu, di tinggi berapa pun. Bidang permukaan = tinggi itu;
  titik silang ray, jalur fog air, dan awal ray refraksi dihitung dari sana. Kalau `WaterDepth` valid, ia yang dipakai.
- Tidak ada estimasi global (yang dulu berkedip): hasilnya per piksel dan berhenti di batas blok yang sama dengan batas sky light.

## Fog air dari luar + sinar matahari di dasar (screenshot: garis lurus pada fog, patch terang seperti digambar, lempeng transparan di bukit)
- `geoWater` (final pass, kamera di atas air, `WaterDepth` valid): dasar = piksel yang LETAKNYA DI BAWAH titik permukaan piksel itu. Jalur fog = jarak asli
  permukaan -> dasar, kedalaman = selisih tinggi. Tanpa sky light (15 level, berundak), tanpa batas `WATER_FOG_FREE_*`, tanpa tepi mask -> tidak ada garis yang ikut pemain.
  Terrain kering di belakang mesh air (lempeng di bukit) tidak diberi air sama sekali (`bedDepth = 0`). Tanpa `WaterDepth` jalur lama tetap.
- `waterAttenDirect` (water_medium.glsl): bagian langsung (matahari) dari cahaya dasar diredam menurut KEDALAMAN (`WATER_SUN_DEPTH_K` 0.14 / blok),
  jauh lebih cepat daripada bagian ambient. Dulu hanya `exp(-sigmaA * depth * 0.35)` dan depth mentok 15 -> bercak terkena matahari tetap terang di kedalaman berapa pun.
- `UW_SURF_DEBUG 1`: kuning = dinding kering dilihat dari bawah tapi waterline tidak ketemu.
