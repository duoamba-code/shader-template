# fix 213: haze / atmosfer dikontrol (belum di-compile dengan albite, belum diuji di game)
- Haze cerah 0.00018 -> 0.00007, diatur waktu (pagi 2.2x, sore 1.5x, malam 1.3x).
- Langit hanya menerima 25% haze cerah (biru kembali, glow putih matahari mengecil).
- Aerosol Mie 1.0 -> 0.6.
- Froxel: ambient ikut redup di tempat teduh; di langit memakai porsi haze langit.
- Tonemap, exposure, bloom, ketinggian, dan hujan tidak diubah angkanya.
- Semua setelan: src/include/lib/haze.glsl (MIE_HAZE di lib/atmosphere.glsl).
