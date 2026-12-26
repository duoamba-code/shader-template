# Fix 134 (belum dikompilasi, belum diuji di game)
- Subsurface daun: memakai suku transmisi shadow map (SSS_THICK_SOFT, SSS_DIRECT_SOFT), bias bayangan daun kembali ke muka asli.
- Tepi render: medan yang memudar jadi warna langit tidak lagi memotong awan.
- Awan: CLOUD_SOFT 0.50; anti posterize (interpolasi noise, langkah cahaya, CLOUD_LIGHT_CHEAP_T 0.12); blue noise mengikuti jitter TAA.
- Bayangan awan lebih gelap: CLOUD_SHADOW 3.4, CLOUD_MS1 0.22, CLOUD_MS2 0.035, CLOUD_AMB_BOTTOM 0.22, TOP 0.64, SKY_BLEND 0.10.
