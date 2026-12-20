# Fix 67: pantulan air tidak lagi "masuk ke dalam air", SSR air lebih bersih
Belum dikompilasi di game (tidak ada Lazurite / Albite di sandbox). Potongan GLSL baru (blok mirror + `ssrMarchT`) sudah lolos kompilasi
WebGL2 dengan stub, dan perilaku sinarnya dicek dengan simulasi numerik (lihat bawah).

## Penyebab
Mirror air (pass akhir, `WATER_MIRROR_FINAL`) memantulkan sinar dari permukaan dengan normal gelombang. Pada pandangan landai (air jauh) kemiringan gelombang
sebanding dengan sudut pandang, jadi sebagian sinar pantul menunjuk KE BAWAH permukaan. Sinar itu menabrak dasar air / sisi pulau yang terendam / kelp,
dan yang ditampilkan sebagai "pantulan" adalah isi dalam air: pita putih-cyan berundak mengikuti teras dasar, pilar di bawah pulau, pantulan yang terlihat
melayang di dalam air. Simulasi (kamera 5 blok, normal gelombang sigma 0.15): sinar yang menunjuk ke bawah = 7% (jarak 30), 10% (60), 20% (100), 27% (jarak 80 dari 3 blok).
Selain itu ketebalan objek SSR (`0.45 + 3% x kedalaman`) = 3.5 blok pada jarak 100: sinar yang lewat DI BELAKANG objek tipis yang jauh tetap dihitung kena (kolom hantu / smear).

## Perbaikan (deferred_mixed_resolution.glsl, lib/ssr.glsl)
1. Normal mirror = gelombang LEMBUT (`WM_SOFT 0.85`, hanya dua layer besar, helper yang sama dengan refraksi) dan kemiringannya mengecil pada pandangan landai
   (`WM_GRAZE_LO/HI/CALM`: 15% dari kemiringan pada pandangan datar). Sebaran elevasi sinar pantul (sumber noise) turun 4-8x untuk air jauh.
2. Sinar yang tetap menunjuk ke bawah dipantulkan naik lagi oleh permukaan (`y = |y|`) dan tidak pernah lebih datar dari `WM_MIN_ELEV 0.015`: 0% sinar ke bawah (dulu 7-27%).
3. Hit yang berada di/bawah permukaan air (`WM_HIT_BELOW 0.25`, fade `WM_HIT_SOFT 0.30`) dibuang: pantulan hanya menampilkan yang DI ATAS air; sinar itu menampilkan langit + awan.
   Hanya untuk air horizontal (air terjun / dinding kolam tetap memakai normalnya sendiri).
4. `traceSSRWater` / `ssrMarchT`: ketebalan objek tipis `SSR_WATER_THICK_ABS 0.30`, `SSR_WATER_THICK_REL 0.010`. `ssrMarch` / `traceSSR` lama tidak berubah (pass SSR engine tetap memakai ketebalan lama).

## Roughness
- `WATER_ROUGHNESS` 0.14 -> 0.09 (deferred_water.glsl). Perlu dicatat: roughness ini hanya dipakai kilau matahari dan Fresnel pass air; pantulan SSR air dibuat di pass akhir dan
  tidak memakai roughness, jadi noise-nya dihilangkan lewat poin 1-4 di atas, bukan lewat roughness.
- Bila pantulan masih terlalu tajam / keras: naikkan `WM_CALM` / turunkan `WM_GRAZE_CALM`. Bila gelombang pantulan terlalu mati: naikkan `WM_GRAZE_CALM` atau turunkan `WM_SOFT`.

## Refraksi efek dalam air
Dicek: warna dasar, caustic, bend caustic, kabut air, jalur cahaya, kabut udara dan sinar volumetrik di pass akhir semuanya memakai piksel hasil refraksi (`uv`, `worldPos`, `waterDir`), tidak ada
yang memakai `uv0` selain mirror (yang memang di permukaan). Yang tidak bisa direfraksi dari pack ini: benda yang digambar engine SETELAH pass ini (kaca / es, partikel, tanaman bila
dirender sebagai blend). Bila ada efek lain yang tampak tidak ikut bergeser, sebutkan efeknya (atau kirim screenshot dengan `REFRACT_DEBUG 1`) agar bisa dilacak.
