# Fix 52: refleksi PBR dibuat seperti Mirai (hanya pembuatan SSR yang milik sendiri)

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## Struktur sekarang = Mirai
- `ScreenSpaceReflections`: material vanilla tanpa override (sama dengan Mirai). Isinya (ray march sendiri, resolve temporal) tetap milik shader ini.
  Kontrak output sama dengan Mirai: `rgb` = warna yang dipantulkan (HDR, pre-exposed), `a` = confidence, TIDAK premultiplied, TIDAK tonemapped.
- `DeferredIndirectSpecular` (`deferred_indirect_specular.glsl`): satu-satunya pembaca `SSRTexture` untuk permukaan opaque. Sama dengan Mirai:
  `SSRParameters.r` sebagai saklar, `unExposeLighting`, `indirectSpecular()` (probe langit + SSR + BRDF LUT, `lib/ibl.glsl` disalin dari Mirai), `preExposeLighting`.
  Hasilnya ditambahkan engine ke scene, persis cara Mirai.
- Pass akhir (`SurfaceRadiance`): tidak ada blok mirror lagi (`FINAL_PASS_MIRROR 0`). Buffer `SSRTexture` dihapus dari material ini (Mirai tidak menambah buffer SSR ke material lain).

## Beda dari Mirai (disengaja)
- `preExpMul = 1.0`: shader ini tidak memakai skema `OVERWORLD_PRE_EXPOSURE_MUL` (pencahayaannya tidak dibagi 100).
- Permukaan air tidak direfleksikan di sini (`INDIRECT_SPEC_WATER 0`): `DeferredWater` punya mirror sendiri, Mirai tidak. Kamera di bawah air: keluaran 0.
- `DeferredWater` masih membaca `SSRTexture` lewat `sampleSSR` (kontrak yang sama), buffer di materialnya dipertahankan (urutan daftar = urutan slot, fix 50).
- Nilai dari `SSRTexture` dibersihkan (NaN / negatif) sebelum masuk pencahayaan.

## Kalau hasilnya aneh
- Refleksi terlalu terang / gelap di blok PBR: skala IBL. `ilight * 0.25` di `lib/ibl.glsl` dan `preExpMul` di pass ini.
- Magenta masih ada: set `INDIRECT_SPEC_WATER` tetap 0 dan matikan SSR di `ssr = vec4(0.0)` (hapus baris `ssr = texture(...)`); kalau magenta hilang = isi `SSRTexture`, kalau tidak = bukan dari pass ini.
