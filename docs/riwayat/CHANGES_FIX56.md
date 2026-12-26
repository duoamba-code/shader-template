# Fix 56: garis SSR / kelp menyala di bawah air, POM stabil

## Bawah air
`deferred_indirect_specular.glsl` menganggap kamera di bawah air bila `FogAndDistanceControl.r < 1e-4` (nilai Mirai). Shader ini memakai `UW_DETECT_START_MAX 0.05` (lib/fog.glsl)
dan uniform `CameraIsUnderwater`. Di bawah air pass itu mengira kamera di atas air: semua permukaan (kelp, pasir) mendapat refleksi langit probe + SSR tanpa fog air,
dan permukaan air mendapat SSR yang memanjang jadi garis. Sekarang `INDIRECT_UW_START_MAX 0.05`, dan dari bawah air pass ini tidak mengeluarkan apa-apa
(`INDIRECT_UW_WATER 0`; cermin dari bawah dibuat pass air). 1 = cabang SSR Mirai.
Catatan: uniform `CameraIsUnderwater` tidak ada di vanilla json pass ini, jadi hanya tes awal kabut yang dipakai.

## POM stabil (tidak zoom)
- `POM_OUTWARD 0.5`: tinggi rata-rata relief tetap di bidang blok. Texel setinggi rata-rata tidak bergeser sama sekali, jadi gambar tidak "membesar / mengecil" waktu kamera bergerak.
  Bagian tinggi menonjol keluar, bagian rendah masuk. (1.0 = semuanya di luar bidang: rata-rata melayang setengah kedalaman = terasa zoom.)
- `POM_DEPTH` 0.14 -> 0.10, `POM_LOWRES_DEPTH_MUL` 1.25 -> 1.0, `POM_MAX_SHIFT` 1.10 -> 0.60, `POM_MIN_VN` 0.06, `POM_GRAZE_VN` 0.22: geseran lebih kecil di sudut landai.
  Garis rata-rata tidak bergeser, jadi bengkok juga berkurang walau pengali sudut kembali agak lebar.
Belum dikompilasi.
