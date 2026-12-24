# Fix 165 (belum dikompilasi, belum diuji di game)
- Kabut aerial: march benda tidak lagi berhenti di permukaan laut virtual (atmosphere.glsl).
- Vol light: march cadangan per piksel (volPrepare / volMarch) dihapus; hanya froxel. Berkas awan (cloudShafts) tetap.
- Subsurface: SSS_THICK_SOFT 1.0, SSS_LEAK_CUT 0.10, SSS_DIRECT_SOFT 0.35, SSS_FILL_THICK 0, gerbang skylight lebih ketat.
- Hujan: RAIN_AMBIENT_MIN 1.0. Genangan = SSR penuh (WET_PUDDLE_SSR) + langit mendung ber-Fresnel (WET_PUDDLE_F0 .. F_MAX).
  Tanah basah lain: Fresnel terbatas WET_FILM_F0 .. WET_FILM_F_MAX.
