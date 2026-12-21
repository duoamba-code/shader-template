# Fix 94 (belum dikompilasi): langit asli di refleksi air, Fresnel dari bawah air jernih, SSR tetap dari pass SSR

## 1. Tidak ada pantulan langit asli: sky probe hanya SATU warna rata (`sky_probe_deferred_shading.glsl`)
Penyebab airnya keruh: probe (kubus yang dipantulkan semua permukaan lewat `DeferredIndirectSpecular`) isinya `v_scatterColor`, satu warna ambient pucat ("flat color in the template").
Di horizon Fresnel air = 1, jadi yang dipantulkan hanya abu-abu pucat itu (x `INDIRECT_WATER_BOOST` 2) = lapisan susu, tanpa warna sunset, gradasi langit, atau horizon.
Sekarang setiap texel setiap sisi probe = langit asli pack ini (`calcSkyColor`, fungsi yang sama yang menggambar langit di layar) pada arah texel itu, seperti probe Mirai:
arah dari `s_SceneDepth` + `v_projPos` + `u_invViewProj`, bawah horizon = warna horizon, fade sisi ke arah tanah (`SkyProbeUVFadeParameters`, `CurrentFace`).
Tidak ada di probe dengan sengaja: piringan matahari (kilau spekular sudah matahari) dan awan (pass air menambah lapisan awan di atas pantulan langit; awan di probe jadi dobel).
Probe dipakai semua permukaan, jadi besi / kaca / dll juga mendapat langit asli, bukan warna rata.

## 2. Fresnel permukaan air dari bawah (`deferred_water.glsl`, `lib/water.glsl`, `deferred_indirect_specular.glsl`)
Penyebab "pudar gelap": alpha pass air = rumus Snell Mirai, `x = dot(-n, refract) * exp(-jarak * 0.15)`, `alpha = 1 - smoothstep(0, 1, x)`. Di zona pantulan total (di luar sudut kritis) `refract` = 0, alpha = 1:
pass air menimpa SEMUA (`dst * (1 - alpha)` = 0) dengan warna fog, jadi SSR yang ditambah `DeferredIndirectSpecular` terhapus. Yang masih bocor hanya di dekat sudut kritis, dikali `exp(-jarak * 0.15)` dan `smoothstep(0.8, 0, ...)`: itu yang terlihat pudar, gelap, dan makin hilang dengan jarak.
Sekarang (`UW_CLEAR_MIRROR 1`): `alpha = waterFresnelBelow(n, dir)` (Fresnel air -> udara eksak, 1 di zona pantulan total), warna = cermin penuh:
`mix(waterFogColor(reflect(dir, n)), warna hit SSR, confidence)`. Tidak ada pengali jarak / smoothstep; di mana SSR tidak kena, yang terlihat adalah air itu sendiri ke arah pantul (bukan versi yang lebih gelap).
`DeferredIndirectSpecular` tidak lagi menambah apa pun di permukaan air dari bawah (`INDIRECT_UW_MIRROR_IN_WATER_PASS 1`), supaya tidak dobel.
Pass air membaca `s_SSRTexture` (buffer baru di `materials/DeferredWater`, slot 9). Tidak ada ray march baru di mana pun: SSR tetap hanya dari pass `ScreenSpaceReflections`.
`UW_WINDOW_FADE` (0 = fisik): > 0 membuat permukaan jauh pelan-pelan jadi cermin.

## 3. SSR dari atas penuh, tidak nanggung
- `INDIRECT_SSR_WEIGHT 0`: bobot SSR = confidence saja (tadinya dikali `SSRParameters.y`, bisa < 1).
- `WATER_ALPHA_MAX 0.5`: alpha pass air dari atas tetap 0.5, dan `INDIRECT_WATER_BOOST 2.0` mengembalikan tepat 1 / (1 - 0.5): refleksi sama di semua kedalaman (tadinya air dalam alpha 0.65 hanya menyisakan 70 %).
  Menggelapnya dasar air dengan kedalaman tetap urusan `WaterExtinction`.

## Kalau ada yang aneh
- Air dari atas masih pucat / tidak ada langit: `INDIRECT_DEBUG 1` (R = SSR aktif, G = IBL aktif). G = 0 berarti engine mematikan probe (IBL off di pengaturan).
- Dari bawah air gelap total di zona pantulan: `s_SSRTexture` kemungkinan tidak ter-bind di pass air (buffer ditambah di material). Tes: `UW_CLEAR_MIRROR 0` mengembalikan fix 93, atau tampilkan `ssr.a` dari pass air.
- Jendela Snell terlalu transparan / kosong: naikkan `UW_WINDOW_FADE` (mis. 0.05).
