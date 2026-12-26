# Fix 189 (belum dikompilasi, belum diuji di game)
- POM hanya dari heightmap asli: POM_ALBEDO_FALLBACK 0, POM_NORMAL_ONLY 0, POM_ENC_HEIGHT 0.
- SSR mengabaikan tumbukan < 0.9 blok (tangan / item dipegang).
- NaN: exposure dan hasil pass indirect + direct dibersihkan dengan san().
- Kilau matahari di air ditutup benda di layar (trace 16 langkah). Penghalang di luar layar belum tertutup.
- Pantulan lingkungan dibatasi AO (specularOcclusion).
- Air: REFRACT_BLUR 3.0 (dulu 0), REFRACT_AMOUNT 1.4 (dulu 1.0).
