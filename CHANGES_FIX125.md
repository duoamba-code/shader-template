# Fix 125
- Jam awan: ViewPositionAndTime.w, kalau 0 pakai Time.x. Jam dari posisi matahari dibuang.
- uniforms/Time.json ditambahkan ke SurfaceRadiance dan DeferredWater.
- CLOUD_WIND 24, 9 (12 blok/s), CLOUD_CHURN 5.
- Mist permukaan (MIST_*) di langit, benda, dan pantulan dengan rumus yang sama.
- Diuji: pustaka lolos kompilasi GLSL ES; build penuh dan tes game belum.
