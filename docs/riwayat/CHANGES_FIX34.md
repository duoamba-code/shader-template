# Fix 34 — posisi Snell window diturunkan
- Gejala: efek Snell mulai di pucuk bangunan, sedangkan blok di permukaan air (gold block) ada lebih rendah.
- `SNELL_SURFACE_DROP` 1.0 (blok): permukaan yang dipakai window / terrain-di-balik-permukaan (waterline search dan bidang gelombang) digeser ke BAWAH sebesar ini. Naikkan kalau masih terlalu tinggi, 0 = seperti fix 33.
- `SNELL_BEND_TERRAIN` / `SNELL_BEND_SKY` tetap ada untuk mengatur kekuatan bias, default 1.0 (fisik, tidak berubah).
- Belum dikompilasi.
