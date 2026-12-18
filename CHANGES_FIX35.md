# Fix 35 — POM hilang di tekstur resolusi rendah (hanya normalmap)
- Dugaan penyebab: pemeriksaan frame tile di `pomParallax` (lib/materials.glsl) menuntut kolom J sama panjang DALAM UV. Tile persegi dalam TEXEL, bukan UV,
  jadi di atlas tidak persegi (umum di pack kecil / 16x, misalnya 256 x 128) semua blok ditolak (`return uv`) -> hanya normalmap yang jalan.
  Atlas 128x biasanya persegi, makanya aman.
- Sekarang tiap kolom J diukur dalam texel sumbu atlasnya sendiri (`T0`, `T1`), toleransi `POM_FRAME_TOLERANCE` 0.30. `tile.tilePx`, `tile.Rinv` ikut disesuaikan.
- Diagnosa kalau masih tidak muncul: `POM_DEBUG_SOURCE 1` — merah = frame tile masih ditolak, abu = dilewati (jarak / sudut / tangga), warna lain = sumber tinggi yang dipakai.
- Belum dikompilasi.
