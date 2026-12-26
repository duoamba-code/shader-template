# Fix 152 (di atas fix 151, belum dikompilasi): SSR tidak ghosting, fog air mengikuti teduh

## 1. Ghosting SSR (`screen_space_reflection.glsl`, resolve)
Tiga penyebab di kode:
- History direproyeksi dengan kedalaman HIT (`hitData.z`) padahal buffer pantulan menyimpan satu nilai per piksel PERMUKAAN, dan `getReflectedColor` memakai konvensi kedalaman lain.
  Titik yang berbeda -> geseran yang berbeda -> jejak saat kamera bergerak. Sekarang kedalaman permukaan piksel itu (`sampleDepth`), konvensi yang sama dengan `getReflectedColor`.
  Reproyeksi di luar layar = tanpa history.
- Tidak ada penolakan berdasar warna: maju membuat benda yang dipantulkan bergeser terhadap permukaan (paralaks bayangan cermin), reproyeksi permukaan tidak tahu itu, warna lama bertahan.
  Sekarang history hanya dipercaya selama masih mirip frame sekarang: beda warna relatif `SSR_REJECT_LO` 0.12 .. `SSR_REJECT_HI` 0.45 (dan beda confidence `SSR_REJECT_ALPHA`) menurunkan bobotnya sampai 0.
- Histeresis "kehilangan hit" (`SSR_NOHIT_KEEP`) kini hanya saat gambar DIAM (geseran < 0.4 px); saat bergerak ia jadi jejak.
- Bobot frame baru saat bergerak 0.80 -> 0.90, mulai di 0.4 px dan penuh di `SSR_TEMPORAL_MOVE_PX` 1.5 px (sebelumnya 1 -> 3 px).
Kalau diam masih berdenyut: turunkan `SSR_TEMPORAL_NEW` (0.18). Kalau masih ada jejak: turunkan `SSR_REJECT_LO` (0.08) dan `SSR_TEMPORAL_NEW_MOVING`->0.95.

## 2. Fog air biru di tempat teduh (`deferred_water.glsl`)
Warna badan air dari atas dihitung dari matahari / langit KAMERA (`waterFogColor`, tidak tahu di mana air itu berada), jadi di bawah atap / pohon / tebing tetap biru terang;
di dalam air (menyelam) pencahayaannya lokal, makanya gelap. Sekarang warna itu dikalikan sky light piksel air (nilai yang sama yang sudah menyembunyikan pantulan langit):
`mix(WATER_SHADE_MIN 0.10, 1, smoothstep(WATER_SHADE_LO 0.25, WATER_SHADE_HI 0.90, skyLight))`. Air di tempat terbuka tidak berubah.
Cahaya blok (obor, lava) tidak dihitung: air gelap di gua yang diterangi obor tetap redup.
