# Fix 156 (belum dikompilasi, belum diuji di game)
- Penyebab fix155 tidak terlihat: RenderChunkPrepass memakai default SunColor = 1 (cerah); engine tampaknya tidak mengisinya di pass itu.
- Efek basah dipindah ke pass deferred (direct, ambient, indirect specular). Prepass dikembalikan.
- RAIN_WET_DEBUG di lib/rain_wet.glsl untuk tes deteksi.
- Pantulan SSR (benda) di genangan belum pasti: pass SSR masih membaca roughness asli.
