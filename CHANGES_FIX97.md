# Fix 97 (belum dikompilasi): di atas fix 96
- Underwater: warna permukaan (fog kalau SSR meleset, SSR kalau kena) disusun di DeferredIndirectSpecular; pass air hanya meredupkan
  yang di belakangnya. Uniform SunDir, SunColor, CameraLightIntensity ditambahkan ke material itu.
  UW_MIRROR_IN_SPECULAR 0 (lib/water.glsl) = perilaku fix 93.
- SSR: gelombang air diredam (SSR_WATER_WAVE), normal menghadap kamera, SSR_THICKNESS_MIN 0.08, isi lubang 2 arah (SSR_FILL_RADIUS).
