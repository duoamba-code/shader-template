# Fix 61 — SSR lebih bersih, pantulan air, refraksi caustic di bagian gelap
Belum dikompilasi.

## SSR (opaque) — `screen_space_reflection.glsl`, `deferred_indirect_specular.glsl`
- Penyebab noise yang ditemukan: (1) resolve temporal menghitung tetangga tanpa hit sebagai HITAM, jadi di tepi pantulan sigma membesar dan clamp history tidak berguna;
  (2) langkah sinar sama panjang dan jumlah langkah / refine mengikuti nilai engine yang kecil.
- Resolve: hanya tetangga yang punya hit dihitung; piksel tanpa hit = tanpa pantulan; kurang dari 3 tetangga = tanpa clamp (tanpa ghost).
- March: langkah tumbuh (`SSR_STEP_GROWTH` 0.025: halus di dekat permukaan, kasar di jauh), minimal `SSR_STEPS_MIN` 40 langkah dan `SSR_REFINE_MIN` 5 langkah binary refine.
- Resolusi rendah: buffer SSR dibaca dengan upsample sadar-kedalaman (4 texel, bobot bilinear x kemiripan kedalaman x confidence; `INDIRECT_SSR_UPSAMPLE`).
  Ukuran buffer SSR itu sendiri ditentukan engine, tidak bisa diubah dari shader.

## Air — `deferred_mixed_resolution.glsl`, `deferred_water.glsl`, `lib/water_waves.glsl`
- Dugaan penyebab SSR air tidak muncul: SSR engine menembak dari kedalaman G-buffer (dasar air, bukan permukaan) dan pass air memakai `WATER_PASS_SSR 0`, jadi air hanya
  mendapat pantulan langit. Sekarang pantulan air dari luar dibuat di pass akhir (`WATER_MIRROR_FINAL 1`): sinar dari permukaan nyata (WaterDepth) dengan normal gelombang,
  hit dibaca dari scene yang sudah dilit di frame INI (resolusi penuh, tanpa noise temporal), langit + awan bila tidak kena, bobot Fresnel (`WM_*`). Pass air hanya menambahkan kilau matahari.
- Kaca: tidak diubah. Kaca digambar di pass forward yang tidak punya depth / warna scene sebagai input.

## Refraksi caustic
- Bend gambar dasar (`CAUSTIC_BEND`) dulu dikalikan `sunOn = lUp * reach * facing * belowSurf` dan blok caustic hanya jalan bila ada cahaya: di bayangan, malam, dan sisi yang membelakangi matahari bend = 0.
  Sekarang bend hanya memakai `belowSurf`; hanya cahaya caustic yang butuh matahari. Lookup shadow map dilewati bila matahari di bawah horizon.
