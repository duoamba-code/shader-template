# Fix 93 (belum dikompilasi): bulatan terang underwater, rays dobel, SSR air tertimpa

1. Bulatan aneh "seperti digambar" (`lib/water.glsl`, `waterFogColor`): kilau menuju matahari memakai `1 / (x * 20 + 0.1)` lalu `min(scat * 4, 8)`. Di seluruh kerucut sekitar 50 derajat
   menuju matahari (di dalam air) hasilnya TERPOTONG di 8 = piringan terang yang rata dengan tepi lembut. Diganti lobus halus `pow(0.5 - 0.5 * dot(sunW, dir), UW_SUN_LOBE)`,
   kenaikan maksimum `1 + UW_SUN_SCATTER` (1.5 -> 2.5x di tengah, 0.5x lebih rendah ke tepi). Kilau ini hanya aktif saat matahari di atas horizon (`sunK`), dan fog dipakai di dua pass
   (pass akhir dan pass air), jadi ia juga ikut dobel.
2. Rays dobel (`deferred_water.glsl`): pass akhir menambah `waterRays` ke SEMUA piksel saat kamera di bawah air (termasuk permukaan air dilihat dari bawah); pass air menambahnya lagi
   (`waterRays(vec3(0), ...)`) pada permukaan itu. Sekarang pass air hanya menambah rays saat kamera di luar air.
3. SSR air tertimpa (`deferred_indirect_specular.glsl`): refleksi permukaan air (probe + SSR) ditulis ke frame di pass ini, lalu DeferredWater menggambar di atasnya dengan
   `dst * (1 - alpha)`, alpha 0.5 .. 0.65 (`WATER_SURFACE_ALPHA`, `WATER_ALPHA_MAX`): refleksinya tinggal 35 .. 50 % dan ditutup warna air. `INDIRECT_WATER_BOOST 2.0` mengembalikannya
   (1 / (1 - 0.5)); kalau air dalam (alpha 0.65) masih terlalu tipis naikkan sampai 2.9, kalau terlalu terang turunkan.
