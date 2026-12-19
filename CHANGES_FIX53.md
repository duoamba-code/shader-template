# Fix 53: refleksi air lewat DeferredIndirectSpecular, seperti Mirai

Koreksi fix 52: air Mirai memang punya SSR, tetapi di `DeferredIndirectSpecular` (cabang `isWaterSurface`), bukan di pass air. Sekarang sama.

- `deferred_indirect_specular.glsl`: `INDIRECT_SPEC_WATER 1`. Dari atas air: `indirectSpecular()` yang sama dengan blok lain (f0 = `WATER_F0`, SSR + probe langit).
  Dari bawah air: bagian SSR dari cabang Mirai (`smoothstep(0.8, 0.0, dot(normal, refract(...))) * exp(-jarak * 0.15)`); warna scatter Mirai dibuang karena pass air shader ini yang menggambar medium.
- `deferred_water.glsl`: tidak membaca `SSRTexture` lagi (`WATER_PASS_SSR 0`). Buffer `SSRTexture` dihapus dari material `DeferredWater`. Pantulan langit dan matahari buatan pass air tetap.
- Sekarang tidak ada material selain `DeferredIndirectSpecular` yang mengikat `SSRTexture`.

## Perlu dicek
- Langit di air bisa dobel: probe langit (indirect) + cermin langit pass air. Kalau air terlalu terang / terlalu pucat, kecilkan `fresnel` cermin langit di `deferred_water.glsl`
  atau matikan probe air dengan `INDIRECT_SPEC_WATER 0` (kembali ke fix 52, air tanpa SSR).
- Belum dikompilasi.
