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
