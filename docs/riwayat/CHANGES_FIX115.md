# Fix 115 (di atas fix 114): SSR berlubang + binary search yang terasa

Belum dikompilasi. Hanya `src/include/screen_space_reflection.glsl` (pass ray march) yang berubah.

## Penyebab lubang
1. **Kedalaman per texel = tangga.** `sampleDepth` memberi satu nilai per texel; di permukaan miring titik potong ray dengan permukaan melompat dari texel ke texel.
   Tes "ray di belakang permukaan" berkedip hidup-mati sepanjang tangga (lubang), dan binary search tidak punya apa-apa untuk dihaluskan di bawah satu piksel
   (hit dan warnanya berundak, sehingga refine "tidak terasa").
2. **Ray yang pernah lewat di belakang silhouette tidak pernah dicek lagi.** Crossing hanya dihitung saat ray berpindah dari depan ke belakang. Setelah ditolak (lewat di belakang tiang / batang pohon),
   `wasBehind` tetap true; kalau ray lalu langsung berada di belakang permukaan lain (tanpa sempat "di depan"), permukaan itu tidak pernah kena: lubang di belakang tiap tiang.
3. **Facing = 1 - dot(normal hit, ray)** (rumus engine) bernilai 0 untuk hit yang normalnya searah ray. Daun / rumput di G-buffer bernormal ATAS: dari permukaan air (ray naik)
   semuanya dianggap permukaan belakang = lubang di pantulan hutan.

## Perbaikan
- `ssrSurfaceDepth(uv)`: kedalaman sebagai permukaan. Di dalam satu permukaan 4 texel di sekitar titik diinterpolasi bilinear (`SSR_SURFACE_TOL` 6 %), di silhouette texel terdekat
  (benda dekat dan jauh tidak pernah dicampur jadi satu titik melayang). Dipakai di binary search dan tes ketebalan: tiap langkah binary menggeser hit sub-texel, hit dan warnanya halus.
- Binary search 6 -> 8 langkah minimum (`SSR_REFINE_MIN`; nilai engine `SSRRayMarchingParams.w` tetap dipakai kalau lebih besar).
- Kesempatan kedua (`SSR_BEHIND_SKIN` 2 %, maks `SSR_SKIN_TRIES` 3 per ray): ray yang sudah di belakang sesuatu dan menyentuh permukaan lain dalam kulit tipis juga di-refine.
- Facing lunak (`SSR_FACING_START` 0.35, `SSR_FACING_LOSS` 0.6): hanya permukaan belakang yang jelas kehilangan confidence, dan tidak pernah semuanya.
- Stride: cap 5 -> 4, growth 0.05 -> 0.04 (objek tipis di kejauhan lebih jarang terlewati).

## Biaya
Refine memakai 4 texelFetch per sampel (sebelumnya 1): hanya saat crossing terjadi, bukan di tiap langkah linear.
Kalau terlalu berat: `SSR_REFINE_MIN 6`, atau `SSR_SKIN_TRIES 0`.
