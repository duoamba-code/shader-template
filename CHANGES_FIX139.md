# Fix 139 (belum dikompilasi, belum diuji)
- Vol light tidak lagi dimatikan saat sunrise / sunset: VOL_LOW_OPACITY + jarak march lebih panjang.
- VolumetricsShadows kembali vanilla (temporal). PopulateVolume baru (include/populate_volume.glsl):
  bayangan untuk berkas + kabut tanah fbm (GF_*). Dibaca di DeferredMixedResolutionSurfaceRadiance.
- Kalau volumetric engine mati, ray march lama dipakai (tanpa kabut tanah).
