# Fix 182 (belum dikompilasi, belum diuji di game): vol light tajam, tetap temporal

- Blur berasal dari grid froxel engine yang kasar. `VOL_USE_FROXEL 0` (lib/common.glsl) + `VOL_FALLBACK 1`: berkas dihitung per piksel di pass akhir
  (march shadow map yang sudah ada, `volSceneRays`), jitter blue noise per frame tetap (`VOL_TEMPORAL 1`, dihaluskan TAA).
- Froxel tidak lagi dibaca di pass akhir, jadi kebocoran warna air lewat froxel (fix 181) juga tidak terjadi.
- Kembali ke froxel: `VOL_USE_FROXEL 1`.
- Konsekuensi: lebih berat per piksel; berkas dari cahaya titik (obor) yang datang lewat froxel tidak ada di jalur ini.
- Kalau berkas terlihat berbintik: naikkan `VOL_STEPS` (lib/volumetric_rays.glsl, sekarang 12).
