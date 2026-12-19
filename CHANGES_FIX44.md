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

# Fix 47 — jendela Snell tanpa march, caustic Gerstner, pergelapan bawah air
- **Scene di luar air tanpa raymarch** (`deferred_mixed_resolution.glsl`): loop 8 langkah dihapus. Gambar di atas air = scene yang digeser satu pergeseran layar yang mulus:
  posisi titik pada sinar BIAS di jarak `UW_WARP_DIST` (48 blok) dikurangi posisinya pada sinar lurus. Satu fetch per piksel; pergeseran tidak bergantung pada isi scene,
  jadi tidak ada lubang dan tidak ada salinan ganda. Piksel hasil geseran dianggap darat bila tingginya (absolut) di atas permukaan (mask air tidak dipakai).
  Arah bias di luar layar = langit saja. Kalau geseran jatuh di air, piksel darat memakai warnanya sendiri (tanpa lubang); `UW_MISS_SKY 1` = langit di situ.
  Batas: siluet bangunan ikut melengkung, tetapi hanya dengan pergeseran satu jarak (tidak ada paralaks per kedalaman).
- **Caustic Gerstner** (`lib/water_caustics.glsl`): tanpa tekstur. 5 gelombang Gerstner, intensitas = 1 / |det(I + F H)| (Jacobian pemetaan sinar, turunan analitik),
  garis terang di tempat gelombang melipat cahaya. Satu fungsi untuk permukaan, dasar, dan sinar volumetrik di bawah air. `waterCausticSlope` juga mengembalikan
  perpindahan dasar (F grad eta, blok) dari gelombang yang SAMA: itu dipakai untuk refraksi caustic (`CAUSTIC_BEND`), sisi terang/gelap garis, dan pemisahan warna.
  Final pass: 1 evaluasi menggantikan 3 tap atlas. Tuning: `CAUSTIC_G_MEAN` (kecerahan rata-rata, tebakan awal 1.25), `CAUSTIC_G_MIN_DET`, `CAUSTIC_G_SPEED`, `CAUSTIC_CONTRAST`.
- **Pergelapan bawah air dari matahari** (`lib/water_medium.glsl: waterSceneDarken`): jalur sinar matahari yang dibiaskan = kedalaman / sin(elevasi), diredam dengan sigma air
  (merah paling cepat hilang). Dipakai untuk kamera di dalam air (jalur fog = jarak ke piksel) dan di luar air (jalur fog = `waterPath`). Dikurangi tebal fog:
  pergelapan = mix(1, gelap, transmitansi fog), jadi di fog tebal scene tidak digelapkan dua kali. `WATER_DARKEN_STRENGTH` 0.85, `WATER_DARKEN_RATE` 0.9.
- Belum dikompilasi.
