# Fix 76 — mirror di seluruh permukaan air + langit Snell terpisah dari fog bawah air

Belum dikompilasi.

## 1. Pantulan (langit / SSR / awan) hanya di air yang punya terrain di bawahnya
- Pass akhir membuat mirror hanya untuk piksel dengan WaterDepth valid. Air terbuka tanpa dasar (depth = far plane) dan texel yang tidak ditulis engine tidak dapat mirror sama sekali,
  sementara pass air tetap menggambar glint spekular di sana (`WATER_MIRROR_FINAL` membuat alpha = 0).
- deferred_water.glsl: `finalMirrors = wdOk && worldPos.y < 0 && viewDir.y < -0.0002` (syarat yang sama dengan pass akhir). Piksel yang TIDAK dimirror pass akhir sekarang dimirror pass air sendiri (alpha = Fresnel, warna = refleksi).
- Air terbuka (`depth >= 1`): sky light G-buffer milik dasar yang tidak ada, jadi refleksi langit + awan dimatikan tepat di tempat tanpa terrain. Sekarang terbuka ke langit menurut arah pantulan (`smoothstep(-0.06, 0.03, R.y)`).

## 2. Langit di Snell window berwarna fog bawah air
- Sebab: `applyWaterFog(langit, tSurf)` dengan `tSurf = 4 / viewDir.y` (jalur miring panjang) memakai `vis = exp(-d * 0.05)` dan mencampur langit ke warna fog; warna fog SEUS gelap ke bawah (`dir.y * 0.5 + 0.5`)
  dan dikali cahaya mata `g_uwEye`, yang dihitung dari `WATER_SURFACE_Y` = 62.9 (bukan permukaan dunia ini) sehingga bisa jadi 0 = hitam.
- `UW_WIN_SKY_SEPARATE 1`: langit di window = cahaya yang turun lewat jalur pendek: `langit * tint * vis + fogAtas * (1 - vis) * UW_WIN_FOG_MIX`, jalur = `tSurf * UW_WIN_PATH_SCALE` (0.35), fog in-scatter selalu warna fog ARAH ATAS.
- `UW_FOG_DOWN_MIN 0.45`: lantai faktor gelap-ke-bawah. `UW_EYE_MIN 0.30`: lantai cahaya mata.
- Kalau dunia kamu tidak punya permukaan laut di y = 62.9, set `WATER_SURFACE_Y` (lib/water_common.glsl) ke tinggi permukaan airnya.

## Tuning
Langit window masih terlalu biru / gelap: turunkan `UW_WIN_PATH_SCALE` atau `UW_WIN_FOG_MIX`. Refleksi air terbuka terlalu kuat: kurva Fresnel `WATER_FRESNEL_F0` / `WATER_REFL_MAX` di deferred_water.glsl.

## 3. Tinggi air adaptif (tanpa konstanta), seperti Mirai
- `WATER_SURFACE_Y = 62.9` dihapus. Mirai tidak punya level laut; ia memakai data frame (WaterDepth, mask, sky light). Sekarang sama: `lib/water_surface_y.glsl`.
- Kamera di bawah air: `uwEstimateSurfaceY` = 6 tap layar. Tap dengan WaterDepth valid memberi permukaan eksak (y absolut); kalau tidak ada, tap dasar air memberi `y dasar + kedalaman air dari sky light`
  (air di atas sebuah titik mengambil sky light, `WATER_SKY_BLOCKS` blok sampai 0); kalau tidak ada keduanya, kedalaman kamera `UW_EYE_DEFAULT_DEPTH` (3 blok). Hasilnya `g_uwSurfY` dipakai untuk:
  cahaya mata (`g_uwEye`), bidang gelombang / window nominal (`UW_WAVE_PLANE_Y`), proyeksi kaustik sinar volumetrik.
- Kamera di luar air, texel tanpa WaterDepth: permukaan = y dasar + kedalaman sky light (minimal 1 blok), per piksel; bukan bidang laut tetap. Berlaku di pass akhir dan pass air.
- Air terbuka tanpa dasar dan tanpa WaterDepth tidak punya tinggi yang bisa diukur: tidak ada fallback bidang laut (dulu memakai konstanta).
- Biaya: 6 tap hanya saat kamera di bawah air (3 fetch per tap).

## 4. Bawah air murni aturan Mirai (fix 77)
- Klasifikasi medium piksel HANYA dari mask `SpecularLighting.r < 1` (`isWaterbody`) + kamera di bawah air. Di badan air: fog air sepanjang jarak penuh kamera -> piksel (cabang bawah air biasa).
  Bukan badan air dan sinar ke atas: udara (scene apa adanya, fog udara, tanpa fog air / refraksi). Tanpa jarak permukaan, tanpa tinggi permukaan, tanpa sky light, tanpa pengaman `UW_SURF_BEYOND` / `tNomSurf`.
  Berhentinya fog air di permukaan = tepi mask, tidak dihitung. Sinar ke bawah selalu air.
- Volumetrik (Mirai: `!isWaterbody ^^ isUndewater`): piksel udara di bawah air tidak dapat shafts air; langit di window dapat shafts sepanjang `UW_RAY_SKY_LEN` (24 blok), tanpa tinggi air.
  Koordinat kaustik shafts tidak lagi digeser ke bidang air: titik itu sendiri (matahari lewat `volShadow` yang menentukan mana yang terang).
- Estimasi tinggi air (`g_uwSurfY`) tinggal dipakai untuk cahaya mata, bidang gelombang window dan tint langit window; kedalaman dari WaterDepth atau sky light.

## 5. Kedip-kedip bawah air (fix 78)
Dua sumber, keduanya per-frame yang tidak stabil:
- `uwEstimateSurfaceY` memilih kelas (tap eksak, lalu tap dasar, lalu default) sehingga kedalaman kamera melompat beberapa blok saat tap muncul / hilang, dan cahaya mata (kecerahan + warna seluruh fog) ikut kedip.
  Sekarang satu rata-rata berbobot (eksak 1, dasar 0.5, prior lemah `UW_PRIOR_WEIGHT` 0.6): satu tap yang berubah menggeser hasil sebagian kecil.
- Klasifikasi udara memakai mask satu piksel; mask itu bising di tepi badan air (garis putus-putus biru gelap di horizon). Sekarang `waterBodyNear` (piksel + 4 tetangga 1.5 texel, udara hanya kalau semuanya udara)
  dan sinar harus naik minimal `UW_DRY_MIN_Y` 0.08 (sinar hampir datar = dasar laut jauh di horizon = air).
- Belum dikompilasi.

## 6. Kedip + langit = warna fog (fix 79)
- Cahaya mata (`g_uwEye`, kecerahan + warna SELURUH fog bawah air) sekarang dari uniform engine `CameraLightIntensity.y` (Mirai: `wFogModulator = luminance(absorb) * CameraLightIntensity.y`), yang sudah dihaluskan engine
  terhadap waktu. Sebelumnya dari 6 tap layar (WaterDepth / sky light) yang di lokasi kelp / tepi geometri berubah tiap frame karena jitter TAA, dan kedipnya mengubah kecerahan semua fog.
  Uniform itu sudah ada di material DeferredMixedResolutionSurfaceRadiance dan DeferredWater (vanilla json), tidak perlu berkas uniform baru.
  `uwEstimateSurfaceY` tinggal dipakai untuk pola gelombang window (bidang lookup), bukan untuk kecerahan.
- Langit di Snell window = langit asli (atmosfer + awan) dikali tint konstan `UW_WIN_SKY_TINT`; tanpa jalur, tanpa warna fog, seperti Mirai (piksel bukan badan air = udara). Peralihan ke air di luar kerucut:
  `windowW` + Fresnel permukaan di pass air.
- Belum dikompilasi.
