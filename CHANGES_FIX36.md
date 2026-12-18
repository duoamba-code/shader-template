# Fix 36 (di atas fix35)
Sisi tanaman (crops, rumput, kelp, daun) yang "invisible" = bug di shader ini, bukan engine / Vibrant Visuals.
- Penyebab: pass pencahayaan tidak pernah membaca subsurface (`unpackSubsurface` tidak ada). Mirai asli memakai wrap diffuse + cahaya tembus (`tDiffuse`).
  Quad tanaman tipis dua sisi: sisi yang membelakangi matahari (1) tidak dapat cahaya langsung (Lambert 0), (2) terbayang oleh quad-nya sendiri di shadow map,
  (3) ambient langitnya dipotong 55% oleh `shadowLambertFactor`. Hasilnya hampir hitam, tampak hilang, tergantung sisi kamera terhadap matahari.
- Perbaikan: `unpackSubsurface` ditambahkan (lib/materials.glsl). `calcDirectionalLightPBR` menerima `subsurface`: sisi depan memakai wrap (`FOLIAGE_WRAP` 0.5),
  sisi belakang menerima cahaya tembus (`FOLIAGE_TRANSLUCENCY` 0.55) dengan shadow dicari dari sisi matahari (offset -nGeo), dan `shadowLambertFactor` tidak lagi
  menggelapkan ambient foliage. Dipanggil dari pass deferred dan forward_shading.
- Belum dikompilasi / belum diuji di game.
