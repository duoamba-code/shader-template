# Fix 192 (belum dikompilasi, belum diuji di game)
- Kabut dobel senja / subuh: froxel engine dipudarkan saat matahari rendah (VOL_DUSK_KEEP 0.15).
- Bocor di sudut: bias kedalaman dibatasi (SHADOW_BIAS_MAX_BLOCKS 0.06); offset SSS hanya untuk daun / tanaman.
- Fog dan berkas air mengikuti siklus matahari (WATER_DUSK_TINT, WATER_NIGHT_DESAT).
