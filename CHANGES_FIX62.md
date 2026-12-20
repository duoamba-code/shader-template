# Fix 62 — pantulan air (SSR + langit) tidak muncul
Belum dikompilasi.
- Mirror air di pass akhir (`WATER_MIRROR_FINAL`) memakai SKY LIGHT DASAR air untuk memutuskan "permukaan terbuka ke langit". Air mengurangi sky light, jadi di
  hampir semua air nilainya < 0.5 -> pantulan langit + awan mati; hanya SSR (kena objek) yang kadang terlihat. Sekarang `WM_SKY_FROM_BED 0`: permukaan dianggap terbuka,
  atap/dinding ditangkap oleh SSR hit; sinar yang menunjuk ke bawah tidak menampilkan langit.
- `WM_DEBUG 1`: R = SSR hit, G = bagian langit, B = Fresnel.
- Kaca: Mirai juga tidak punya SSR untuk kaca (hanya pass SSR engine untuk G-buffer opaque + air). Kaca di pack ini tetap memantulkan langit dan awan di pass forward.

## Fix 63
- Build error: `CLOUD_HDR_MAX` hanya didefinisikan di deferred_water.glsl, tapi dipakai mirror air di pass akhir (kode fix61). Sekarang didefinisikan juga di sana.
