# Fix 163 (belum dikompilasi, belum diuji di game): hujan benar-benar hujan
Lolos preprocessor (tanpa redefinisi / include hilang), kurung seimbang. Belum lewat compiler GLSL.

## Satu angka hujan untuk semuanya
- `common.glsl`: `RAIN_START 0.08` .. `RAIN_FULL 0.60` (nilai engine = 1 - SunColor.r) -> `rainAmount()` 0..1. Dipakai lighting, atmosfer (gWet), post, genangan, air.
  Dulu lighting memakai nilai mentah dan atmosfer memakai smoothstep(0.15, 0.95): gerimis masih bersinar, kabut / awan baru muncul belakangan.

## Cahaya langsung = matahari dikurangi tebal dan gelap awan (lib/lighting.glsl)
- Matahari: `exp(-RAIN_CLOUD_TAU x hujan)` (Beer-Lambert, TAU 7). Gerimis awal masih ada cahaya dan bayangan, hujan deras tersisa ~0.1% (bayangan hilang).
- Cahaya langit: x `rainAmbientKeep` = lerp(1, `RAIN_AMBIENT_MIN 0.28`, hujan) = kegelapan awan, plus abu-abu (`RAIN_AMBIENT_DESAT`).
- `RAIN_SUN_CUT` dan `RAIN_AMBIENT_DIM` dihapus (diganti di atas). `RAIN_SKY_DIM 0.32` (dulu 0.40): langit dan kabut lebih gelap.
- color_post_processing.glsl: `AE_RAIN_BIAS 0.50` (dulu 0.60) dan gambar akhir dipudarkan / didinginkan (`RAIN_POST_DESAT 0.30`, `RAIN_POST_TINT`). Alasan "masih terang":
  auto exposure menutup sebagian redupnya adegan.

## Sangat berkabut
- `FOG_EXT_RAIN 0.0035` (dulu 0.0014): jarak pandang ~40-60 blok di hujan penuh (BLOCK_METERS = 24 m). Berlaku untuk kabut aerial, langit dan volumetric.

## Genangan (lib/rain_wet.glsl)
- fbm 3 oktaf dari worley yang SAMA (slice 64 px dari rand.png, bilinear manual): 12 texelFetch, hanya di permukaan atas yang basah, tanpa hitungan noise.
- Sebaran fbm dihitung dari rand.png (mean 0.456, std 0.110): `WET_PUDDLE_LEVEL 0.52` = ~28% tanah, sama dengan satu oktaf dulu; `WET_PUDDLE_SOFT 0.07`.
- `WET_PUDDLE_F0 0.20` (dulu 0.08): Fresnel dasar genangan (dipakai pass indirect dan SurfaceRadiance).

## Air saat hujan (lib/water.glsl)
- Fresnel dari atas naik: F0 `WATER_RAIN_F0 0.06`, eksponen `WATER_RAIN_FRESNEL_POW 2.0`, `WATER_RAIN_FRESNEL_FULL 1.4` (berinterpolasi dengan gWet).
- Warna fog air / bawah air memudar: matahari di air x `rainSunTrans`, cahaya langit x `rainAmbientKeep` (dulu 0.05 dan 0.5), hamburan didesaturasi (`WATER_RAIN_DESAT 0.55`)
  dan diredupkan (`WATER_RAIN_DIM 0.80`) di `waterInscatter` (satu tempat, jadi bawah dan atas permukaan sama).
- Air keruh: `WATER_TURB` = WATER_TURBIDITY x (1 + `WATER_RAIN_TURBID 2.5` x hujan): hamburan partikel naik, jarak pandang bawah air turun.
- Tidak diubah: `water_extinction.glsl` (pass pengali dari atas) punya koefisien sendiri tanpa gWet.
