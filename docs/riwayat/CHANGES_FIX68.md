# Fix 68: mirror air mengikuti undak dasar air, air jauh di horizon

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## 1. Pantulan berundak mengikuti terrain di bawah air
Blok mirror (pass akhir, `WATER_MIRROR_FINAL`) mengambil normal permukaan dari `s_Normal` di piksel air. Normal G-buffer di piksel itu milik apa yang ada DI BELAKANG air (dasar, riser teras, sisi pilar pulau),
bukan milik permukaan air. Dasar yang datar dan riser yang tegak punya normal berbeda, sehingga `flatWaterM` / `WM_SIDE` berpindah sepanjang tiap undak: pantulan awan dan pulau terpotong mengikuti bentuk tangga
terrain dan terlihat seperti berada di dalam air, bukan overlay di permukaan.
Sekarang normalnya dihitung dari permukaan air itu sendiri: `waterSurfaceNormal()` membaca posisi permukaan tetangga dari `WaterDepth` (dua tetangga per sumbu, yang paling dekat jaraknya dan masih permukaan yang sama),
`cross` keduanya. Air horizontal = vektor atas (bersih), air tegak (air terjun, dinding kolam) tetap memakai bidangnya sendiri. Di atas ~40 - 80 blok dipaksa horizontal (presisi depth membuat bidang berisik).
Normal G-buffer tidak dipakai lagi oleh mirror.

## 2. Air jauh di horizon tampak hanya terrain
`wdOk` mensyaratkan sinar piksel turun lebih curam dari -0.005 (sekitar 0.3 derajat). Air yang lebih dekat ke horizon dari itu tidak dianggap air sama sekali: tanpa fog air, tanpa refraksi, tanpa mirror, jadi yang terlihat
hanya terrain di bawahnya. Sekarang batasnya `WATER_HORIZON_MIN 0.0002`: texel `WaterDepth` yang valid memang permukaan air.

## Catatan
- Refraksi (`pixelRay.y < -0.01`) dan fallback laut (`WATER_SEA_FALLBACK`) tidak diubah: refraksi memang tidak perlu untuk air yang sangat jauh.
- Bila pantulan masih terlihat berundak, kirim screenshot dengan `WM_DEBUG 1` (R = confidence SSR, G = langit terlihat, B = Fresnel): garis undak di salah satu kanal menunjukkan kanal mana yang masih bergantung pada dasar.
