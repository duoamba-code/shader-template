# Fix 38 (di atas fix36/37) - tanaman / crops hilang = POM
- POM tidak lagi aktif di varian alpha test (`!GEOMETRY_PREPASS_ALPHA_TEST_PASS`).
- Vertex: `v_partialFace` juga 1 untuk quad miring (tanaman silang) dan dinding vertikal yang tidak di grid blok (quad crops di 0.25 / 0.75, panel) -> tidak ada POM.
- Fragment: texel cutout (alpha < 0.999 di uv asli) tidak pernah memakai uv hasil geser POM; sebelumnya uv bergeser jatuh di bagian transparan tile -> tanaman terpotong.
- `PLANT_DEBUG` kembali 0 (diagnostik fix37 dimatikan).
- Belum dikompilasi.
