# Fix 44 — underwater: garis horizon dan pemandangan luar ganda
- Garis kecil di horizon bawah air: dasar laut JAUH tepat di horizon (sinar hampir datar) dianggap darat di atas permukaan karena mask air (`waterBodyAt`) hanya mencakup jarak terbatas.
  Piksel itu dapat shading udara tanpa fog air -> strip balok berwarna tanpa kabut. Sekarang darat di atas air hanya diakui kalau hit-nya ada di belakang titik sinar memotong
  permukaan nominal (`UW_SURF_BEYOND` 0.85, memakai `WATER_SURFACE_Y` dan `SNELL_SURFACE_DROP`), atau permukaan nyata (WaterDepth) memang ada. Sinar hampir datar memotong permukaan
  ratusan blok jauhnya, jadi dasar laut jauh kembali berfog air.
- Pemandangan luar tampak ganda: dengan `UW_REFRACT_ABOVE 0` bangunan di atas air digambar lurus di tempat aslinya, tetapi piksel langit di sekitarnya (jendela Snell) masih
  men-march sinar terbiasnya dan menemukan bangunan yang sama -> salinan kedua yang terbelokkan. March jendela sekarang hanya jalan kalau `UW_REFRACT_ABOVE 1` (bangunan ikut dibiaskan,
  satu gambar konsisten); kalau 0, jendela hanya menampilkan langit + awan. Sekaligus menghemat 8 langkah march per piksel jendela.
- Belum dikompilasi. Kalau ingin bangunan ikut membengkok seperti di air sungguhan: `UW_REFRACT_ABOVE 1`.

## Koreksi (fix 45)
- Arah perbaikan "ganda" dibalik: yang dibuang adalah salinan LURUS (scene asli di tempat aslinya), bukan refraksi jendela Snell. Dari bawah air tidak ada yang terlihat di
  tempat aslinya; semua yang di atas permukaan hanya terlihat lewat sinar yang dibiaskan. `UW_REFRACT_ABOVE` sekarang 1: bangunan / darat di atas air ikut dibiaskan
  bersama langit (satu gambar). `UW_MISS_SKY 1`: kalau sinar bias sebuah piksel darat tidak menemukan apa pun di layar, yang tampil langit, bukan salinan lurus piksel itu.
  Perbaikan garis horizon (`UW_SURF_BEYOND`) tetap.

- Fix 46: error build `!UW_MISS_SKY` (operator ! pada konstanta int di GLSL) diganti `UW_MISS_SKY == 0`. Hanya pass DeferredMixedResolutionSurfaceRadiance yang gagal; 52 pass lain termasuk RenderChunkPrepass (POM) berhasil dikompilasi.
