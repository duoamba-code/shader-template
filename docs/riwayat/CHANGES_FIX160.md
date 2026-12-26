# Fix 160 (belum dikompilasi, belum diuji di game)

- Gelombang Gerstner (tile 0 `pack/textures/rand.png`) sudah ada di `lib/water_classic.glsl` tetapi amplitudonya nol (`WATER_CALM 1`, `WATER_CALM_WAVES 0`). Sekarang `WATER_CALM 0`: gelombang, refraksi (digerakkan gelombang yang sama) dan caustic Gerstner kecepatan penuh.
- Refraksi satu sampel: `REFRACT_ABERR 0`, `REFRACT_BLUR 0` (dulu aberasi 3 kanal x 5 tap blur).
- Fresnel air (`waterReflFresnel`, lib/water.glsl): `F0 + (1 - F0) * ((1 - NdotV) * 1.1)^3`. Dekat pemain pudar, makin jauh makin cermin penuh. Atur `WATER_FRESNEL_POW`, `WATER_FRESNEL_FULL`.
