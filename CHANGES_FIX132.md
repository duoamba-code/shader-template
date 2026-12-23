# Fix 132 (belum dikompilasi, belum diuji di game)
- Awan (clouds.glsl): sisi teduh lebih gelap (CLOUD_SHADOW 3.0, CLOUD_MS1/MS2, CLOUD_AMB_BOTTOM/TOP), putih ditekan (CLOUD_WHITE_KNEE), menyatu dengan langit (CLOUD_SKY_BLEND).
- Berkas awan: sampel dari kamera sampai lapisan awan (dulu tetap 40-700 blok). Tetap 4 sampel.
- Normal / direct light: NORMAL_STRENGTH 0.90, RELIEF_BLOCK_STRENGTH 0.45, NORMAL_DIRECT_*, DIRECT_SPEC_MAX.
- POM: POM_DEPTH 0.15; langkah per texel dibagi 1.5 sehingga jumlah langkah tetap.
- Subsurface: geometri alpha-test (FOLIAGE_*), sisi samping blok saat noon (NOON_*). Lookup bayangan tetap satu.
