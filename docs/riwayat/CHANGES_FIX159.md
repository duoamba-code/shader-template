# Fix 159 (belum dikompilasi dengan albite, belum diuji di game)
Lolos glslangValidator (dengan stub): lib/lighting, lib/pbr, lib/direct_light. File lain belum diuji kompilasi.

## Hujan: mendung, berkabut, terlihat seperti hujan
- Penyebab "masih terang": saat hujan matahari masih 20% (sudah ~2x ambient) dan ambient tidak diredupkan; fix158 juga menggandakan eksposur (AE_BIAS 2.0). Cahaya langsung itu juga yang menimpa pantulan genangan.
- lib/lighting.glsl: `RAIN_SUN_CUT 0.96` (dulu 0.8), `RAIN_AMBIENT_DIM 0.38` (baru), `RAIN_AMBIENT_DESAT 0.85` (dulu 0.7).
- lib/atmosphere.glsl: `FOG_EXT_RAIN 0.0014` (dulu 0.0007), `RAIN_SKY_DIM 0.40` (langit dan kabut hujan, dulu 0.5).
- color_post_processing.glsl: eksposur x `AE_RAIN_BIAS 0.60` saat hujan penuh (`rainMood()` dari SunColor.r). Auto exposure menutup 80% dari redupnya adegan, jadi tanpa ini hujan tetap terang. Kalau engine tidak mengisi SunColor di pass ini (nilai 0), tidak ada efek.
- weather_forward.glsl: tetes hujan `RAIN_STREAK_ALPHA 0.55` (dulu 0.1) dan dinyalakan oleh cahaya langit (`RAIN_STREAK_SKY 2.2`), bukan oleh matahari yang kini hampir nol.

## Genangan / basah
- Fresnel tidak dibatasi: genangan memakai envBRDF penuh tanpa pengali (1 - sqrt(roughness)), tanpa potongan sudut landai (R.y mulai 0, dulu 0.03..0.15), `WET_PUDDLE_F0 0.08`. WET_REFL_BOOST dihapus.
- pass indirect: pantulan genangan diangkat ke Fresnel penuh (`puddleK`), jadi langit di genangan tidak lagi dikali (1 - sqrt(roughness)).
- lib/rain_wet.glsl: `WET_PUDDLE_DARK 0.45` (dulu 0.80), `WET_FILM_DARK 0.78` (dulu 0.88): tanah basah lebih gelap sehingga pantulan terbaca.

## Logam
- Difusnya sudah nol (albedo x (1 - metalness), F0 = albedo). Yang membuatnya kusam adalah pantulan yang dikali (1 - sqrt(roughness)) dan SSR/awan yang berhenti di roughness 0.35.
- pass indirect: pantulan logam diangkat ke (1 - 0.5 x roughness) (batas `METAL_REFL_BOOST_MAX 3`).
- pass SurfaceRadiance: pantulan benda / awan logam sampai roughness `METAL_REFL_MAX_ROUGH 0.60` (hanya piksel logam).
- lib/pbr.glsl calcAmbientSpecular: logam hanya dipudarkan sedikit oleh roughness (di tempat teduh).
- Tidak ada sampel tambahan untuk bukan-logam.

## Subsurface lebih halus, tanpa biaya
- lib/direct_light.glsl: percabangan keras (`useSss`, `noonSide > 0.01`) yang membuat offset bayangan 0.07 blok dan normal bayangan melompat diganti nilai kontinu (`sssK`). Jumlah sampel shadow map tetap satu.
- Isian sisi blok saat siang ikut ketebalan (`SSS_FILL_THICK 0.6`), tepinya memudar, bukan tepi shadow map. `SSS_DIRECT_SOFT 0.85` (dulu 0.7).
