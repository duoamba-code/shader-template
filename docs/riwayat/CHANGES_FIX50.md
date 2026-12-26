# Fix 50: PBR magenta setelah pass SSR dibuat

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox). Dibandingkan dengan Mirai (`screen_space_reflection.glsl`, `deferred_indirect_specular.glsl`, `lib/ibl.glsl`).

## Yang dibandingkan dengan Mirai
- Material `ScreenSpaceReflections`: sama dengan Mirai (config.json + vanilla json, 7 buffer: GbufferDepth, GbufferNormal, GbufferRoughness(uint), HiZBuffer, InputTexture, PreviousReflectionBuffer, RasterColor). Tidak ada ketidakcocokan deklarasi di sini.
- Mirai TIDAK menambah buffer apa pun ke material lain untuk SSR: `SSRTexture` dibaca di `DeferredIndirectSpecular` (pembaca asli di vanilla json) lalu dikomposit engine. Di shader ini `SSRTexture` ditambahkan manual ke `SurfaceRadiance` (slot 11) dan `DeferredWater` (slot 9).

## Penyebab yang ditemukan
1. Daftar `buffers` di `material.json` kedua material itu diurutkan abjad (SSRTexture di tengah daftar), padahal nomor slot di `buffers/*.json` SSRTexture paling akhir (11 / 9).
   Di Mirai urutan daftar = nomor slot di semua material. Ketidakcocokan ini muncul persis saat SSR ditambahkan (fix 48). Sekarang urutan daftar = urutan slot (SSRTexture dan WaterDepth di akhir, nomor slot tidak diubah).
2. `SSRTexture` ditulis sebagai HDR (hasil inverse tonemap sampai ratusan) ke buffer yang formatnya dipilih engine. Format 8 bit / float kecil memotong HDR per kanal, kanal hijau dan biru/merah lepas sendiri-sendiri = magenta/cyan di refleksi terang.
   Sekarang SSR menyimpan warna TONEMAPPED 0..1 (premultiplied) dan `sampleSSR` membalik tonemap-nya. Resolve history ikut (history sudah tonemapped).

## Kalau masih magenta
- `SSR_DEBUG` di `lib/ssr_sample.glsl`: 1 = confidence SSR (abu), 2 = warna refleksi. Magenta di mode 2 = isi `SSRTexture` yang salah (bukan matematika PBR).
  Magenta di mode 1 dan 2 menghilang tapi muncul di mode 0 = matematika PBR di pass akhir.
- Cadangan (belum dikerjakan): pindahkan pembacaan `SSRTexture` ke `DeferredIndirectSpecular` seperti Mirai.
