# fix 275
- Snell window kembali menampilkan langit (aturan fix 270 berbasis s_WaterDepth dicabut).
- Bawah air, di luar kerucut Snell (viewDir.y < 0.55): selalu air, supaya latar jauh menyatu.
- Kompilasi: DeferredMixedResolutionSurfaceRadiance (+ DeferredWater kalau fix 274 belum). Belum dikompilasi.
