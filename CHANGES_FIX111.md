# Fix 111 (di atas fix 110)

Belum dikompilasi. Tidak ada kode debug baru.

## Fade bawah air yang menggelap / tidak menyatu (`deferred_indirect_specular.glsl`, cermin permukaan air dari bawah)
Permukaan dari bawah = `refl * a`, `refl = mix(warna medium, SSR, bobot SSR)`. Dua penyebab gelap:
1. Saat SSR tidak kena apa-apa, `refl` = `waterFogColor` arah PANTULAN (menghadap ke bawah, `UW_FOG_DOWN_MIN` 0.45 = lebih gelap), sedangkan fog semua piksel lain
   memakai arah PANDANG. Melihat ke atas ke permukaan = pita gelap. Sekarang medium arah pandang (`waterFogColor(worldDir)`): warna yang sama dengan fog di sepanjang sinar itu.
2. Warna hasil SSR = frame sebelumnya di titik hit (dasar laut gelap) yang hanya terkena fog dari kamera ke hit. Jalur cermin lebih panjang (kamera -> permukaan -> hit),
   jadi sekarang diberi kabut air sejauh kamera -> permukaan `UW_SSR_HAZE` kali: dekat = pantulan, jauh = warna fog. Mask SSR yang berbintik (debug 2) tidak lagi terlihat sebagai
   tambalan gelap karena kedua sisinya (SSR dan medium) menyatu dengan jarak.
`UW_SSR_HAZE` 1.0: lebih besar = pantulan jauh lebih cepat melebur ke fog, 0 = cara lama (tanpa haze).
