# Fix 126: sambungan kabut dengan langit

1. `atmosphere.glsl` / `atmEdge`: peleburan tepi mulai 0.66 (dulu 0.78), lebih lembut untuk benda di atas horizon.
2. `sky_view.glsl` / `calcSkyColor`: saat hujan, mist langit tidak lagi terkena `atmRain` dua kali.
3. `deferred_mixed_resolution.glsl`: di kejauhan, `gSunVis` dikembalikan ke 1 supaya sama dengan langit.

Belum dikompilasi. Kalau tepi terlalu berkabut: `EDGE_FADE_START` 0.72.
