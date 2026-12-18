# Fix 35 (dasar: fix33; fix34 diabaikan)
Deteksi underwater tidak diubah (masalahnya memang `pack/fogs` + `biomes_client.json`, tambahkan dari Mirai asli).
- Caustic lebih lembut: pola dirata-rata 2 tap sebelum dikuadratkan (`CAUSTIC_SOFT_ON` / `CAUSTIC_SOFT`), skala 13/10 blok (sebelum 8/6), `CAUSTIC_CONTRAST` 1.1 (1.8),
  `CAUSTIC_MAX` 2.4 (6.0), `CAUSTIC_INTENSITY` 0.5, relief 0.22 dengan tap 0.35 blok.
- Refraksi bed dari caustic sekarang sebuah SUDUT (radian) x jarak, bukan geseran tetap dalam blok: benda dekat nyaris tidak bergeser,
  tidak lagi "trippy". `CAUSTIC_BEND` 0.010, `CAUSTIC_BEND_MAX` 0.018, `CAUSTIC_BEND_DIST` 18, `CAUSTIC_BEND_SPREAD` 0.5.
  Tap relief dan gradien refraksi memakai 3 sampel yang sama (biaya sama dengan sebelumnya, x2 tap blur).
- Permukaan air (deferred_water): `WATER_ROUGHNESS` 0.08, `WATER_REFL_MAX` 0.92, `WATER_FRESNEL_GAIN` 1.15 -> refleksi langit/scene lebih kuat di sudut landai (mirip SEUS).
- `WATER_CENTER_TINT` lebih terang (0.62, 0.80, 0.86), power 3.0: dasar air terlihat jelas saat memandang ke bawah.
- Belum dikompilasi / belum diuji di game.
