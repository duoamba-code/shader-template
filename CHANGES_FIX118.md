# Fix 118: atmosfer, aerial, absorpsi diganti versi baked (bedrock_atmos_lut)

- `pack/textures/rand.png`: tile ke-4 (layer 3) = `sky_atlas.png`.
- `lib/sky_data.glsl` (baru): transmitansi & irradiance dari atlas sebagai konstanta (32 elevasi, 50 m), untuk vertex shader / pass tanpa rand.png.
- `lib/sky_view.glsl` (baru): langit, bintang, cakram, pantulan langit dari atlas.
- `lib/atmosphere.glsl`: ditulis ulang; aerial perspective fisik. Mie di kabut jarak isotropik; lobus Mie (g 0.9076) di volumetric light.
- Matahari / ambient / awan / warna shaft dari transmitansi & irradiance baked.
- Air: koefisien serapan & hamburan `sky_water.glsl`; juga di `water_extinction.glsl` (angka disalin, ubah di dua tempat kalau mengubah turbidity).
- `DeferredIndirectSpecular`: material.json + buffer CausticsTexture (slot 9). BELUM terbukti engine mem-bind-nya; kalau pantulan langit hitam: `SKY_REFL_ATLAS 0`.
- Tidak dipakai: `sky_planet.glsl` (luar angkasa).

## Setelan
`SKY_BRIGHT` (kecerahan langit), `AERIAL_DIST_SCALE` (tebal kabut), `SKY_AMBIENT_SCALE` (ambient), `WATER_TURBIDITY`, `UW_BRIGHT`, `WATER_FOG_MIE`, `VOL_CORE_WEIGHT`.
