# Fix 178 (belum dikompilasi dengan albite, belum diuji di game)
- PopulateVolume dan VolumetricsShadows TIDAK ditimpa lagi: dipakai yang vanilla (26.70).
  Hapus PopulateVolume.material.bin dan VolumetricsShadows.material.bin lama dari mcpack.
- Komposit SurfaceRadiance: warna * a + rgb x (10 / lux) x VOL_SHAFT_BOOST 3.0.
- VOL_AERIAL_SUN 0.25.
- VOL_DEBUG 1: atas = status, bawah = isi froxel mentah.
