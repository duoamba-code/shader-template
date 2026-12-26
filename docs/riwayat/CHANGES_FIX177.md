# Fix 177 (belum dikompilasi dengan albite, belum diuji di game)
Metode volumetric dari Mirai (bambosan, MIT: LICENSE_MIRAI).
- Baru: VolumetricsShadows sendiri (bayangan per froxel + temporal).
- PopulateVolume menulis cahaya tersebar + extinction (dulu hanya panjang teduh).
- Komposit: warna * a + rgb. Berkas awan dan march per piksel hanya lewat VOL_FALLBACK 1.
- VOL_SHAFT_DENSITY 0.002, VOL_AERIAL_SUN 0.35 (common.glsl).
