# Fix 117 (di atas fix 116, belum dikompilasi): lubang diganti stretch, SSR lebih ringan

## Stretch, bukan lubang (`screen_space_reflection.glsl`)
Sinar yang lewat di belakang benda tipis (batang pohon, tiang, tepi) menolak crossing-nya (tes ketebalan) = lubang di pantulan. Sekarang crossing pertama yang ditolak diingat; kalau
tidak ada hit sungguhan, ia dipakai bila sinar berada di belakang permukaannya kurang dari `SSR_STRETCH_RATIO` (0.25) dari kedalamannya. Warna benda itu jadi "ditarik" menutup celah,
confidence turun sampai `SSR_STRETCH_CONF` (0.7) di tarikan terjauh. `SSR_STRETCH 0` = lubang seperti fix 116. Rasio lebih besar = tarikan lebih panjang (juga lebih banyak bayangan tarikan di bawah benda).

## Lebih ringan
- Langkah kasar 192 -> 112 (`SSR_STEPS_MIN`), stride tumbuh lebih cepat (growth 0.04 -> 0.06, cap 4 -> 5): jangkauan layar hampir sama; jangkauan maksimum 800 -> 480 stride (`SSR_REACH_MAX`).
- Binary search 8 -> 5 langkah; hanya 2 langkah terakhir yang membaca kedalaman permukaan 4 texel (`SSR_REFINE_SURFACE`), sisanya 1 texel.
- `SSR_SKIN_TRIES` 3 -> 1. Gap fill radius 4 -> 3.
- Piksel lebih jauh dari `SSR_MAX_VIEW_DIST` (128 blok) tidak mendapat SSR.
- Statistik tetangga untuk clamp history (9 tap, tiap tap fetch kedalaman + reproyeksi) hanya dihitung di piksel yang bergerak lebih dari `SSR_STATS_MOVE_PX` (0.6 px); radius maks `SSR_STATS_RADIUS` 1.
  Gambar diam tidak butuh clamp, jadi biayanya hilang di sana.
- Mask awan di pass air: 40 -> 24 langkah, refine 4 -> 3.
