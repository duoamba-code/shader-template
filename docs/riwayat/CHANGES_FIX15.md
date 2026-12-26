# Fix 15

Belum dikompilasi (tidak ada Lazurite di lingkungan edit). Build dulu, kalau ada error kirim lognya.

## Akar masalah utama: tinggi permukaan air
`WATER_SURFACE_Y = 62.9` (sea level vanilla). Di world dengan air di y rendah, `surfH` jatuh ke tebakan "3 blok di atas kamera".
Efeknya: Snell window memotong terrain (pilar), bidang caustic / sinar salah.
- Baru `lib/water_level.glsl`: `estimateUwSurfRel()` mengukur tinggi permukaan dari 12 tap layar (tinggi piksel + kedalaman dari sky light).
  Hasil di `gUwSurfRel` (water_common.glsl), dipakai final pass, water pass, dan volumetric rays.
- `WATER_LEVEL_MODE 0` + `WATER_SURFACE_Y` = tinggi air world kamu, kalau sea level-nya tetap (lebih stabil dari estimasi).

## Caustic hilang saat kamera di dalam air
Dasar air memakai `waterDepthAt` (sky light), yang hampir 0 di air dangkal / menengah -> `belowSurf` = 0 -> caustic mati.
Sekarang kedalaman = max(sky light, kedalaman geometris di bawah permukaan estimasi) (`uwD`, `cauPlane`).
Efek samping: redaman cahaya `waterLightAtten(uwD)` bawah air jadi lebih fisik (lebih gelap di dalam).

## Vol rays air mengikuti player
- Kecerahan tergantung ketinggian relatif kamera (`exp(p.y*K)`), sekarang kedalaman di bawah permukaan (`exp(-dSurf*K)`).
- Radial beams hanya fungsi sudut pandang (menempel di kamera): `VOL_UW_BEAMS 0.0`. Garis caustic di dalam march tetap terikat dunia.
- Permukaan pakai `gUwSurfRel`.

## Snell window
- Klasifikasi terrain di atas air: geometri (di atas permukaan estimasi) + cek sky light piksel (`terrainAbove`), jadi pilar bawah air tidak terpotong.
- Tepi window memudar mulai `SNELL_EDGE_START` (sin^2 0.78) ke sudut kritis, tidak lagi lingkaran keras.

## Matahari menembus awan
`applyClouds`: bagian sangat terang (disc + glare) diblok `trans^3` dan hanya 25% ikut fade jarak (`CLOUD_SUN_PEAK_*`).

## PBR 16x
Belum ada perubahan kode (decode MER/normal di materials.glsl terlihat benar). Diagnosa: `POM_DEBUG_SOURCE 1` di lib/materials.glsl.
Warna per blok: hijau = heightmap, biru = normal RGB, kuning = edge-normal, magenta = brightness albedo, merah = frame tile ditolak, abu = dilewati.

# Fix 16 (menggantikan bagian "tinggi permukaan air" di atas)
Estimator `water_level.glsl` DIHAPUS: nilainya loncat per level sky light -> redaman cahaya / kecerahan sinar berkedip.
Tidak ada lagi tinggi permukaan, cap y, atau tebakan dunia di kode bawah air:
- Ray ke bawah dari kamera di air pasti kena benda di dalam air. Ray ke atas yang kena terrain: terrain "di atas air" bila sky light piksel itu utuh (`UW_DRY_DEPTH`). Ray ke atas yang tidak kena apa-apa keluar lewat permukaan.
- Caustic bawah air: gerbang kedalaman dibuang (`belowSurf` = 1 bila kamera di air).
- Vol rays bawah air: shadow map dibaca di titik march itu sendiri (sudah memuat penghalang di atas air), tanpa entry point permukaan. Faktor kedalaman dibuang, `VOL_UW_BEND 0`.
- Snell window: normal permukaan = normal yang tersimpan di piksel itu (yang sama dipakai water pass, `UW_SURFACE_NORMAL`), fallback gelombang. `UW_WAVE_GAIN` 2.4 -> 1.0 (fisik). Tepi window memudar ke sudut kritis.
- Satu-satunya konstanta: `UW_WINDOW_PATH` (panjang jalur air nominal untuk fog window + posisi lookup gelombang).

# Fix 17
- Terrain di atas air dikenali dengan sky light < UW_DRY_DEPTH (3 blok): sebelumnya 0.5, sisi terrain yang agak teduh dianggap terendam -> blok gelap/datar ("lubang").
- Jalur air window dibatasi di depan terrain yang kena ray (tSurf = min(nominal, 0.95*jarak)): menghilangkan batas lurus yang ikut pemain.
- Terrain kering yang tidak ketemu oleh march memakai warnanya sendiri, bukan langit.

# Fix 18
- Fog air dari luar (kamera di atas air): panjang jalur fog dulu dibatasi `kedalaman sky light / kemiringan pandang`. Sky light cuma 15 level,
  jadi di laut dalam kedalaman mentok -> ada batas fog lurus yang ikut tinggi pemain, dan hanya beberapa area kecil yang berkabut penuh.
  Sekarang kedalaman 8..13 blok (`WATER_FOG_FREE_START/END`) berpindah mulus ke jalur penuh (seluruh jarak pandang di dalam badan air, sesuai mask).

# Fix 19
- Batas fog biru-hijau di bawah air yang ikut tinggi kamera: dinding/terrain yang kena ray dan berada di atas horizon kamera (viewDir.y > 0.03)
  dianggap "terrain kering" lewat tebakan sky light (`UW_DRY_DEPTH`) lalu diganti warna window/TIR yang datar. Sekarang hanya ray yang tidak kena apa-apa
  (langit / permukaan) yang jadi Snell window; terrain tetap permukaan bawah air biasa dengan fog.
- Direct light menembus fog: bagian HDR (di atas 1.0, = matahari) sebuah warna sekarang diredam lebih cepat per blok (`WATER_DIRECT_EXTRA`, water_medium.glsl)
  sebelum transmittance + in-scatter, supaya fog menutupi direct light di kejauhan. 0 = mati.

# Fix 20
- Pembatas fog saat kamera di bawah air: water pass memantulkan permukaan dengan alpha = Fresnel (1 di luar sudut kritis). Permukaan tidak punya depth sendiri,
  jadi di piksel yang di belakangnya ada terrain (dinding), SSR mulai dari terrain, bukan dari permukaan, dan sering miss -> seluruh piksel diganti warna fog datar.
  Tepi area itu = garis air di dinding, yang bergeser mengikuti kedalaman kamera. Sekarang alpha dikalikan `confidence` SSR (x `UW_TERRAIN_MIRROR`)
  bila ada terrain di belakang permukaan, jadi bila trace gagal, dinding + fog dari final pass tetap terlihat.

# Fix 21
- Snell window dari bawah air: lookup gelombang memakai `viewDir * tSurf` (panjang nominal dari kamera), jadi xz-nya bergeser saat pemain naik / turun.
  Sekarang lookup di titik ray memotong bidang tetap di y absolut `UW_WAVE_PLANE_Y` (= `WATER_SURFACE_Y`, atur ke tinggi air world-mu). Fog window tetap nominal.
- Refraksi caustic lebih terasa: `CAUSTIC_BEND` 0.05 -> 0.26, `CAUSTIC_RELIEF` 0.22 -> 0.40, toleransi sampel bengkok dilonggarkan.
- Shadow map: cascade jauh digambar engine tanpa alpha cut-out (kelp / daun jadi kotak penuh). Kekuatan bayangan memudar dengan jarak
  (`SHADOW_FAR_START/END/STRENGTH` di lib/shadow.glsl) di shadow permukaan dan di `volShadow` (caustic reach + sinar).
