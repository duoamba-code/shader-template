# Fix 34
- Penyebab underwater "flat": deteksi bergantung pada `FogAndDistanceControl.r` (fog start = 0), tapi `pack/fogs` + `biomes_client.json` Mirai tidak ada di template,
  jadi fog start air tidak pernah 0. Dua flag engine dari fix 33 hanya terdaftar di 2 material dan belum tentu terisi di pass deferred.
- `pack/fogs/*` dan `pack/biomes_client.json` dikembalikan dari Mirai (tanpa warna permukaan air, hanya fog_identifier) supaya fog start air = 0 lagi.
- Pass forward (renderchunk, actor, item, particle, mesh fallback, glow ink, single block) sekarang mendeklarasikan `CausticsParameters` (sudah ada di material.json
  semuanya; dipakai Mirai asli sebagai tes underwater, `.a > 0`) dan makro `CAMERA_IS_UNDERWATER_UNIFORM` bila `CameraIsUnderwater` dideklarasikan.
- `lib/fog.glsl isUnderwaterFog()`: urutan sinyal = CausticsParameters.a, CameraIsUnderwater, CameraUnderwater...x, lalu fog start. Satu fungsi, semua pass.
- Belum dikompilasi / belum diuji di game.
