# Fix 66: refraksi air gaya SEUS, SSR air bersih, fresnel 0.2, caustic lebih kecil, underwater gelap ala SEUS
Belum dikompilasi di game (tidak ada Lazurite / Albite di sandbox). Potongan GLSL baru (water_medium, caustic, refractFetch) sudah lolos glslangValidator dengan stub.
Snell window tidak diubah.

## Refraksi (deferred_mixed_resolution.glsl, WaterRefraction SEUS di composite3)
- Rumus offset disamakan: uv += (naik - normal gelombang) view xy x saturate(tebal air) x 0.125 x 1.82 / kedalaman permukaan. `REFRACT_STRENGTH 0.2275` (dulu 0.5), pembagi memakai kedalaman linear permukaan (bukan jarak radial), `REFRACT_NEAR 1.0` (dulu 3.0).
- Aberasi kromatik SEUS: R/G/B bergeser 1.82 / 2.02 / 2.22 (`REFRACT_ABERR`, `REFRACT_ABERR_G/B`). Dipakai juga di fetch warna caustic-bend.
- Blur menurut kedalaman (pengganti mip 1..4 SEUS): `REFRACT_BLUR` px x (1 - exp(-tebal x 0.4)), 5 tap. 0 = mati.
- Tetap dari fix 65: pergeseran satu sampel, bobot depth halus, fade tepi layar.

## SSR air
- Penyebab: refleksi air ada dua jalur. (1) DeferredIndirectSpecular memakai roughness permukaan (probe langit diburamkan, SSR dipudarkan menurut roughness) + buffer SSR setengah resolusi temporal; (2) mirror di final pass. Dua-duanya dijumlahkan.
  `INDIRECT_SPEC_WATER 0`: jalur (1) tidak lagi memantulkan air. Satu mirror: final pass, full resolusi, frame ini.
- Normal pantulan ditenangkan (`WM_CALM 0.45`, jauh `WM_CALM_FAR 0.2`): riak kecil melempar sinar pantul ke arah beda tiap piksel (aliasing = noisy dan tidak jelas). Fresnel memakai normal yang sama.

## Fresnel
- `WM_F0 0.2`, `WM_POW 3.0` (dulu 5), `WM_GAIN 1.0`, `WM_MAX 1.0`: air jauh (sudut landai) hampir penuh memantulkan langit. Sinar yang meleset menunjukkan langit penuh mulai R.y = `WM_SKY_EDGE` 0.03 (dulu 0.12).

## Caustic
- `CAUSTIC_PATTERN_SCALE 0.5` (lib/water_caustics.glsl): panjang gelombang caustic dikali 0.5. Fade jarak ikut mengecil.

## Bawah air (lib/water_medium.glsl, `UW_SEUS 1`)
- Fog: visibility = exp(-d x 0.05); warna scene x pow((0.4,0.75,1.0) x 0.99, d x 0.125 + 0.25); dicampur ke warna fog.
- Warna fog: hue (0.05, 0.8, 1.0), x (dot(view, up) x 0.5 + 0.5), glow ke arah matahari, diredam cahaya di mata (`g_uwEye`, kedalaman kamera dari WATER_SURFACE_Y, 15 blok = 0) dan makin biru saat dalam. `UW_FOG_BRIGHT 0.22` (fog lama kira-kira 0.45): jangkar terang, ubah bila perlu.
- Permukaan di bawah air: kurva sky light SEUS (1 - (1 - L)^0.45, pangkat 3) bagi bagian langit, sqrt(L) bagian matahari (`UW_DIM_SUN_SHARE 0.5`), menggantikan waterLightAtten x waterSceneDarken. `UW_DIM_STRENGTH 0` = kembali ke yang lama.
- Dari luar air tidak berubah. `UW_SEUS 0` mengembalikan seluruh medium lama.
