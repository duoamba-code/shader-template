# Fix 35 — POM hilang di tekstur resolusi rendah (hanya normalmap)
- Dugaan penyebab: pemeriksaan frame tile di `pomParallax` (lib/materials.glsl) menuntut kolom J sama panjang DALAM UV. Tile persegi dalam TEXEL, bukan UV,
  jadi di atlas tidak persegi (umum di pack kecil / 16x, misalnya 256 x 128) semua blok ditolak (`return uv`) -> hanya normalmap yang jalan.
  Atlas 128x biasanya persegi, makanya aman.
- Sekarang tiap kolom J diukur dalam texel sumbu atlasnya sendiri (`T0`, `T1`), toleransi `POM_FRAME_TOLERANCE` 0.30. `tile.tilePx`, `tile.Rinv` ikut disesuaikan.
- Diagnosa kalau masih tidak muncul: `POM_DEBUG_SOURCE 1` — merah = frame tile masih ditolak, abu = dilewati (jarak / sudut / tangga), warna lain = sumber tinggi yang dipakai.
- Belum dikompilasi.

# Fix 35b — POM: tajam per piksel, relief normal, self shadow, lebih ringan
- `POM_PIXEL_SHARP` 0.85 / `POM_EDGE_MIN`: blend antar texel dipersempit ke pita ~1 piksel layar di tepi texel (bilinear biasa = bulat). 0 = bilinear lama, 1 = sejajar piksel penuh.
- `POM_LOWRES_DEPTH_MUL` 1.6 -> 1.25 (kedalaman terlalu "dipaksa" di 16x).
- Relief normal (`POM_RELIEF`): kemiringan height field di titik hit ditambahkan ke normal (tile <= 64 px), jadi pass lighting menggelapkan sisi relief yang membelakangi matahari.
  Tidak butuh arah cahaya di prepass, jadi tetap terlihat dari jauh. Bobot: albedo 1.0, enc `POM_RELIEF_ENC` 0.4, sumber lain `POM_RELIEF_OTHER` 0.7.
- Self shadow: dugaan penyebab tidak muncul = uniform `LightWorldSpaceDirection` di prepass tidak diisi engine (tetap default). Prepass sekarang juga mendeklarasikan
  `DirectionalLightSourceWorldSpaceDirection` (ditambahkan ke vanilla/RenderChunkPrepass.material.json) dan memakainya kalau ada. `POM_DEBUG_SHADOW 1` menampilkan faktor bayangan.
- Lebih ringan: layer per texel 1.0 (tile <= 32 px) dengan minimum 4 (dulu 10), layer berkurang menurut jarak, refine 6 -> 5, enc radius 4 -> 3, enc max layer 24 -> 14.
  Hitungan kasar tekstur enc: dulu sampai ~35 evaluasi x 32 fetch, sekarang ~15 evaluasi x 24 fetch.
- SSR: `SSR_STEPS` 96 -> 64, refine 7 -> 6 (stride tiap langkah ikut membesar untuk ray panjang).
- Belum dikompilasi.

# Fix 37 — POM: garis melengkung dan posisi goyah
Dugaan penyebab (dari screenshot sudut landai):
- Geseran parallax = kedalaman x tan(sudut) tumbuh tanpa batas di sudut landai. Dulu dipotong dengan `POM_MAX_SHIFT` (skala nonlinear) dan POM mati mendadak di `POM_MIN_VN`
  -> garis tile melengkung dan ada tepi bergerigi. Sekarang kedalaman memudar halus antara `POM_MIN_VN` 0.10 dan `POM_GRAZE_VN` 0.45 (geseran tetap kecil, tanpa pemotongan).
- Ukuran tile diukur dari invers matriks J yang tidak stabil di sudut landai, jadi ukuran "bernapas" per piksel -> gambar bergoyang. Sekarang ukuran tile dihitung dari
  |d(uv) x ukuran atlas| / |d(blok)| (tanpa invers, dibobot sumbu layar yang lebih baik), lalu di-snap ke pangkat dua terdekat (toleransi 12%) atau bilangan bulat.
  Sudut tile juga di-snap ke texel bulat bila selisihnya < 0.2 texel. Kerangka tile jadi identik di setiap piksel.
- Layer pencarian: minimum 6 (dulu 4), pengurangan menurut jarak maksimum 25% (dulu 50%), supaya hasil hit tidak meloncat saat jarak berubah.
- Debug: `POM_DEBUG_SOURCE 1` merah = kerangka tile ditolak. Belum dikompilasi.

# Fix 38 — Snell window tanpa refraksi + deteksi kamera bawah air dari uniform (seperti Mirai)
- Mirai tidak punya batas permukaan/bawah air per piksel. Ia hanya memakai uniform engine `CameraIsUnderwater.r` (status kamera, satu nilai per frame)
  di pass air; Snell window-nya cuma mengatur alpha, tanpa membelokkan adegan di atas air. Jadi refraksi window dihapus, bukan deteksinya yang diganti.
- `UW_SNELL_REFRACT 0` (deferred_mixed_resolution.glsl): bagian atas air (langit + daratan di atas permukaan) dilihat lurus, tanpa march refraksi. 1 = kembali ke window terbias.
- Fog bocor: tepi window (`windowW` < 1) memudar ke `winFallback`, yang memberi fog air sepanjang SELURUH jarak ke terrain di belakang permukaan.
  Sekarang terrain di belakang permukaan (`uwThroughSurface`) hanya kena fog air sepanjang kaki kamera -> permukaan (`tSurf`).
- `isUnderwaterFog()` (lib/fog.glsl): `CameraIsUnderwater.r > 0` ATAU tes fog start lama. Dipakai di pass akhir dan pass air (keduanya mendefinisikan `UW_CAMERA_UNIFORM`);
  pass lain tetap memakai tes fog start. Pass akhir mendapat uniform lewat `materials/DeferredMixedResolutionSurfaceRadiance/uniforms/CameraIsUnderwater.json`
  (format sama dengan `uniforms/Time.json` di Mirai). Kalau uniform itu tidak terisi di pass akhir, perilaku sama seperti sebelumnya (jatuh ke tes fog start).
- Belum dikompilasi.

# Fix 39 — refraksi Snell kembali, fog air memakai aturan Mirai
- `UW_SNELL_REFRACT 1`: window terbias lagi (march refraksi seperti sebelum Fix 38). Fix 38 lain tetap: fog tepi window hanya sepanjang kaki kamera -> permukaan, deteksi `CameraIsUnderwater`.
- `UW_MIRAI_GATE 1`: aturan `isWaterbody` Mirai. Dari bawah air, piksel yang menghadap ke atas, mengenai terrain, TIDAK di badan air (mask `SpecularLighting.r` = 1 dan sky light
  utuh, `UW_DRY_STRICT`) dan tidak punya permukaan terukur dari `WaterDepth` dianggap daratan / bangunan di atas permukaan: dilihat lewat permukaan (`uwThroughSurface`),
  bayangan udara normal, fog air hanya sepanjang jalur window nominal (`surfDist = tSurf`), bukan sepanjang seluruh jarak. Piksel di dalam badan air tetap memakai fog air penuh.
- Belum dikompilasi.

# Fix 40 — PBR lebih selektif + bayangan 40% lebih gelap
- Refleksi permukaan adaptif (deferred_mixed_resolution.glsl, lib/ssr.glsl): `smoothness = (1 - smoothstep(0.16, 0.58, roughness))^SSR_SMOOTH_POWER (2)`, jadi pudar halus mengikuti roughness,
  bukan menyala di semua blok yang berpotensi memantul. Sinar yang tidak mengenai apa-apa hanya memantulkan langit bila mengarah ke atas (`SSR_SKY_HORIZON`, R.y) dan makin sedikit
  makin kasar permukaannya. Refleksi dari hit layar tidak dikurangi selain oleh kurva roughness.
- Spekular ambient (lib/pbr.glsl `calcAmbientSpecular`): fade roughness 0.6..1.0 -> 0.35..0.9.
- Bayangan: `SHADOW_SKY_KEEP 0.60` (lib/common.glsl). Sky ambient di dalam bayangan dikali 0.6 (40% lebih gelap) lewat `shadowLambertFactor`; area terang, gua (tanpa sky light), dan block light tidak berubah.
- Belum dikompilasi.

# Fix 41 — di luar Snell window permukaan tidak tembus, gelombang dari bawah bergerak
- Penyebab bangunan terlihat tembus dengan tambalan: (1) mask air (proyeksi matahari) juga mencakup dinding di atas air, jadi dinding yang "basah" menurut mask tidak pernah masuk jalur window dan
  kena fog air penuh; (2) `winFallback` memakai warna terrain sendiri (hanya difog) di luar window; (3) pass air memakai normal G-buffer DINDING untuk Fresnel/mirror di piksel itu (tambalan), dan
  `alpha *= UW_TERRAIN_MIRROR * confidence` membiarkan terrain terlihat.
- Final pass: deteksi atas-air dari bawah hanya dari sky light (`UW_DRY_DEPTH`), mask tidak dipakai. `winFallback = waterFogColor(viewDir)`: di luar window hanya medium (cermin), tidak ada terrain.
- Pass air: piksel terrain di atas air (`dryAbove`) memakai normal gelombang animasi di bidang dunia-tetap (lookup sama dengan final pass), tanpa trace dari terrain, alpha = Fresnel penuh.
  Normal G-buffer hanya dipakai bila benar-benar normal permukaan (WaterDepth valid atau langit terbuka); selain itu normal gelombang animasi (`waveNormal`, `ViewPositionAndTime.w`),
  sebelumnya texel yang tidak ditulis memberi normal datar sehingga cermin dari bawah tidak bergerak.
- Belum dikompilasi.

# Fix 42 — perbaikan error kompilasi DeferredWater
- `dryAbove` tidak terdeklarasi (deferred_water.glsl:204): edit Fix 41 untuk trace SSR tidak sengaja mendarat di blok permukaan dari ATAS. Dikembalikan di sana, dan dipasang di blok dari bawah air (tempat `dryAbove` dideklarasikan).

# Fix 43 — klasifikasi air/udara persis Mirai
- Pembatas yang mengikuti player: permukaan "nominal" `UW_WINDOW_PATH / viewDir.y` adalah bidang 4 blok di atas KAMERA, ikut naik turun bersama player; klasifikasi dinding lewat sky light /
  haveSurf bergantung padanya dan pada kuantisasi sky light (tepi bergerigi di dinding).
- `UW_CLASSIFY_MIRAI 1`: aturan Mirai saja. Dari bawah air, piksel menghadap ke atas yang kena terrain dan TIDAK di badan air (`SpecularLighting.r` = 1) adalah udara: shading udara
  (`g_airOnly` di lib/fog.glsl membuat `applyAerial` memakai fog udara), tanpa fog air (`UW_DRY_WATER_TINT 0`), tanpa refraksi (`UW_REFRACT_ABOVE 0`). Sinar ke bawah selalu air.
  Pass air menutupnya dengan permukaan (opak di luar Snell window). Langit tetap lewat window berefraksi.
- Pass air: `dryAbove` memakai ambang sky light longgar (`UW_DRY_DEPTH_W 10`) hanya untuk memutuskan permukaan menutup piksel itu (pass air tidak punya buffer mask).
- Belum dikompilasi.
