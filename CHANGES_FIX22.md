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

# Fix 27 — air dari luar: tanpa mask, refraksi sungguhan
Dua gejala dari screenshot: (1) fog air berbentuk poligon bergaris lurus di pasir yang mengikuti matahari / pemain, (2) refraksi tampak seperti
geseran tekstur (mirip POM) dengan lapisan kaku di atasnya.
- Akar masalah: kamera di luar air memutuskan "ada air di sini" dari MASK caustic (`SpecularLighting.r < 1`) dan sky light. Mask itu hanya area yang
  cahayanya lewat air (proyeksi badan air searah matahari, hanya di sekitar pemain), bukan badan air. Poligon di pasir = proyeksi blok air itu.
  Penerimaan refraksi juga memakai mask yang sama, jadi sebagian piksel dibiaskan + berkabut dan tetangganya tidak -> dua perlakuan berdampingan.
- Sekarang SEMUANYA dari `WaterDepth`: air ada di sebuah ray bila permukaan asli ada di depan scene (`wdOk`). Jalur air = jarak permukaan -> titik yang
  dilihat; kedalaman cahaya (`uwD`) = selisih tinggi permukaan dan titik itu. Tidak ada mask, sky light, tinggi laut, atau penghalusan tap.
  Dihapus: `waterBodyAt`, `waterBedDepthAt`, `waterFogDepthAt`, `WATERMASK_ENABLED`, `WATER_MIN_DEPTH`, `WATER_FOG_MIN_DEPTH/SMOOTH_PX/FREE_*`.
- Refraksi sungguhan (bukan geseran uv): ray piksel dibengkokkan di titik permukaan dengan normal gelombang (IOR 1.33), di-march ke depth buffer
  (`REFRACT_STEPS` + `REFRACT_REFINE` bisection), dan yang dilihat adalah titik yang kena. Warna, lampu, caustic, bayangan, dan fog diambil dari titik itu,
  jalur fog = panjang jalur terbias. Hit hanya diterima bila di bawah permukaan dan di sepanjang ray (bukan wajah benda di depan air).
  Gagal -> coba setengah bengkok -> lurus, jadi tepinya mengecil halus, bukan terpotong.
- Udara (haze, sinar volumetrik, awan) mengikuti ray piksel asli sampai permukaan. Sebelumnya sinar volumetrik dihitung sampai dasar, lalu pass air
  menambah sinar lagi sampai permukaan: sinar muncul dua kali (lapisan kaku). Sekarang hanya sampai permukaan di kedua pass.
- Pass air: wajah air yang tidak horizontal (air terjun, sisi kolam di tepi tanah) memantulkan hanya `WATER_SIDE_REFL` (0.3) dari Fresnel, supaya tidak
  menjadi lembaran kaca pucat bertepi lurus di atas scene.
- Debug: `REFRACT_DEBUG 1` merah = dibiaskan, biru = march tidak menemukan apa-apa (pandangan lurus).
- Belum dikompilasi.

# Fix 28 — POM di tekstur 16x
Gejala: pack PBR 16x tidak menampilkan POM sama sekali, 128x normal. Penyebabnya tidak bisa dipastikan dari sini (isi texture set tidak ada), jadi
POM sekarang memeriksa isi datanya sendiri (`POM_AUTO`, lib/materials.glsl) dan tidak lagi bergantung pada format pack:
- Sekali per piksel, `pomProbe` membaca GRID x GRID (4 x 4) texel tile (hanya tile <= 64 px) dan mengukur relief sumber yang dipakai:
  heightmap (range max - min), normal ter-encode (rms langkah tepi), atau normal RGB (rms kemiringan).
- Relief lemah -> kontrasnya dinaikkan (tidak pernah diturunkan; maks `POM_AUTO_MAX_GAIN` 8): heightmap diregangkan dari level atas yang terukur,
  normal ter-encode / normal RGB lewat gain. Pack yang sudah kuat tidak berubah (batas `POM_AUTO_*_TARGET`).
- Data kosong (di bawah `POM_AUTO_EMPTY_*`) -> relief dari kecerahan tekstur warna (jalur albedo), jadi tidak ada lagi blok tanpa parallax.
- `POM_DEBUG_SOURCE 1`: cyan = data kosong lalu dialihkan ke kecerahan warna. Warna lain: hijau heightmap, biru normal RGB, kuning normal ter-encode,
  magenta kecerahan warna, merah frame tile ditolak, abu-abu dilewati (jarak / sudut / tangga).
- `POM_AUTO 0` mematikan semuanya. Belum dikompilasi.

# Fix 29 — kamera di dalam air tidak terdeteksi
- `isUnderwaterFog()` (lib/fog.glsl): ambang awal fog `1e-4` -> `UW_DETECT_START_MAX 0.05`; opsional lewat fog end (`UW_DETECT_END_MAX`).
- `UW_DETECT_DEBUG 1` (deferred_mixed_resolution.glsl): batang nilai `FogAndDistanceControl` + kotak hijau/merah = hasil deteksi.
- Belum dikompilasi.

# Fix 30 — efek air hilang di luar dan di dalam
Dibandingkan dengan fix20..26: sejak fix25 (dari dalam) dan fix27 (dari luar) keputusan "ada air di ray ini" hanya dari `WaterDepth` (`wdOk`).
- `wdOk` sekarang diperiksa secara geometri: dari luar permukaan harus di bawah kamera dan di depan scene, dari dalam harus di atas kamera dan ray ke atas.
- `WATER_SEA_FALLBACK 1`: kalau `WaterDepth` tidak ada dari luar, permukaan = bidang laut di dalam mask badan air (cara fix 26).
- Deteksi kamera (fix 29) tetap; `#if` dengan float diganti saklar `UW_DETECT_END_ENABLED` (log build). Belum dikompilasi.

# Fix 32 — kamera di dalam air: efek hilang
Akar masalah yang paling mungkin: seluruh efek bawah air (kabut, caustic, Snell window, sinar) bergantung pada satu tes, `FogAndDistanceControl.r < ambang`.
Nilai itu bukan bendera "kamera di air", hanya awal fog; kalau pack / versi game / biome memberi nilai lain, semuanya mati sekaligus.
- Deteksi utama sekarang bendera engine `CameraIsUnderwater` (yang dipakai pass air vanilla). Dideklarasikan di pass akhir (SurfaceRadiance) dan pass air;
  uniform-nya ditambahkan ke `src/vanilla/DeferredMixedResolutionSurfaceRadiance.material.json` (tanpa itu pass akhir tidak mengenal uniform-nya).
  Tes fog lama tetap sebagai sinyal kedua (atau saja: `UW_DETECT_FLAG_ONLY 1` = hanya bendera). Makro `CAMERA_IS_UNDERWATER_UNIFORM` menjaga pass lain
  yang meng-include fog.glsl tetap jalan.
- Dari dalam air tidak lagi memakai `WaterDepth` (`UW_USE_WATERDEPTH 0`, di kedua pass). Kalau buffer itu berisi hal lain dari dalam, semua piksel di atas
  horizon dianggap "terrain di balik permukaan" -> tanpa fog / caustic / sinar. Kembali ke cara sebelum fix 25: garis air dicari dari sky light + jalur
  window nominal.
- `UW_DETECT_DEBUG 1`: kotak kedua = bendera engine saja (hijau = 1). Kotak pertama = hasil gabungan. Bandingkan di atas dan di bawah air.
- Belum dikompilasi.
