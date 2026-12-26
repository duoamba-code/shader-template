# fix 215 (belum di-compile dengan albite, belum diuji di game)
- Bloom: ambang keras 0.70 -> transisi halus mulai 0.05; kekuatan 0.12 -> 0.50; halo tidak lagi dikurangi setengah warna dasar secara berlebihan (hanya tumpah ke piksel lebih gelap).
- Kalau tetap tidak ada bloom: BLOOM_DEBUG 1 (lib/common.glsl) untuk melihat nilai BloomParams.
