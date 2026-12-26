# Fix 102 (build error diperbaiki: kurung if): refleksi langit PBR, Snell lembut, pita gelap underwater
1. Sky reflection default (`sky_probe_deferred_shading.glsl` = SATU warna rata, jadi pantulan tanpa gradasi/horizon/glow matahari).
   `INDIRECT_ANALYTIC_SKY 1` (deferred_indirect_specular.glsl): di overworld, langit pantulan semua permukaan (air + blok PBR) dihitung dari atmosfer pack
   (`calcSkyColor` pada arah pantul, roughness menarik arah ke normal, di bawah horizon digelapkan). `indirectSpecular()` (lib/ibl.glsl) dapat 2 argumen baru.
   Nether/End tetap probe engine. 0 = perilaku lama. Awan air tetap ditambah di DeferredWater (bagian positif awan - langit), jadi tidak dobel.
2. Snell terlalu tajam (lib/water.glsl): tepi 0.20 (~1 derajat) -> `WATER_WINDOW_EDGE 0.60` (~10 derajat); normal gelombang diratakan sebagian
   (`WATER_WINDOW_FLAT 0.65`) supaya tepi tidak bergerigi; lantai Fresnel dielektrik asli (air -> udara) pada permukaan air, naik halus ke 1 di sudut kritis.
   Piksel non-permukaan di pass air hanya memakai bagian jendela (tanpa lantai Fresnel).
3. Pita gelap / warna tidak menyatu underwater:
   a. Cermin (TIR) yang meleset memakai warna fog ARAH PANTUL (ke bawah), bukan arah pandang (ke atas, lebih terang) -> tidak ada sambungan terang/gelap di horizon.
   b. Langit di jendela diberi haze air sesuai jarak ke permukaan (`WATER_WINDOW_HAZE 0.75`, di pass air: alpha = a + (1-a)*k, warna = fog*(1-a)*k)
      sehingga jendela menyatu dengan warna air. Dua pass memakai `waterSurfaceAlpha` yang sama.

# Fix 103 (belum dikompilasi): blending air satu pass, SSR tidak lagi tipis
- Penyebab: refleksi air ditulis di DeferredIndirectSpecular lalu pass air menimpa dengan dst * (1 - alpha) (atas) atau ditambahkan sesudahnya (bawah);
  hasilnya tergantung urutan pass dan refleksi tipis / tidak nyambung dengan badan air.
- Sekarang SELURUH komposit permukaan air ada di DeferredWater (buffer SSRTexture slot 9 ditambahkan lagi, urutan terakhir seperti fix 50):
  * dari atas: hasil = dst * (1 - A) + C, A = F + (1 - F) * alpha, C = F * refleksi + (1 - F) * (warna air * alpha). Makin kuat Fresnel, alpha naik,
    badan air / dasar makin tertutup (energi kekal). Refleksi = SSR kalau kena, kalau tidak langit analitik + awan.
  * dari bawah: A = a + (1 - a) * k, C = a * cermin + (1 - a) * k * fog (cermin = SSR atau fog arah pantul).
- DeferredIndirectSpecular tidak menulis apa pun untuk permukaan air (INDIRECT_WATER_ABOVE 0, INDIRECT_WATER_COMPOSED_IN_WATER_PASS 1); blok PBR tetap.
- WATER_REFL_STRENGTH (deferred_water.glsl) menguatkan / melemahkan Fresnel air; WATER_SURF_F0 0.02 = air sungguhan.

# Fix 104 (belum dikompilasi): magenta di fix 103
- Penyebab: urutan pass = DeferredWater -> SSR -> DeferredIndirectSpecular. `SSRTexture` belum ada saat pass air jalan (kosong = magenta). Buffer SSRTexture dihapus dari DeferredWater.
- Pembagian tugas (urutan ini juga alasan fix 101 benar: pass specular ditambahkan SESUDAH pass air):
  * DeferredWater: hanya menentukan berapa banyak yang di belakang air bertahan. Atas: A = F + (1 - F) * alpha (Fresnel menaikkan alpha), warna air * (1 - F), plus lapisan awan * F.
    Bawah: A = a + (1 - a) * k, warna = fog * (1 - a) * k (haze jendela).
  * DeferredIndirectSpecular: menambah seluruh refleksi. Atas: F * (SSR kalau kena, kalau tidak langit analitik), tanpa probe dan tanpa boost 2.0. Bawah: cermin * a seperti fix 102.
- F, kelihatan langit, dan alpha Snell dipakai bersama lewat lib/water.glsl (`waterReflFresnel`, `waterReflVis`, `waterSurfaceAlpha`) supaya dua pass selalu sepakat.
- `WATER_REFL_STRENGTH` / `WATER_SURF_F0` sekarang di lib/water.glsl.

# Fix 105 (belum dikompilasi): permukaan dari bawah cara Mirai, SSR menang atas langit / awan
- Underwater (lib/water.glsl, deferred_water.glsl, deferred_indirect_specular.glsl), rumus asli Mirai:
  x = dot(normal, refract(dir, -normal, 1.333)); alpha = smoothstep(1, 0, x * exp(-dist * 0.15)); bobot SSR = smoothstep(0.8, 0, x) * exp(-dist * 0.15).
  Tidak ada tepi keras: permukaan jadi solid pelan-pelan menurut sudut DAN jarak. Warna permukaan = mix(fog arah pandang * alpha, SSR, ssr.a * bobot):
  fog arah pandang = warna yang sama dengan badan air di arah itu (menyatu), SSR menang dengan alphanya sendiri (smoothstep(0, 0.6) dan "* a" dihapus).
  Haze jendela diturunkan 0.75 -> 0.40 (peralihan jendela -> air sekarang sudah halus dari ramp Mirai).
- SSR dari atas: `INDIRECT_SSR_ALPHA_GAIN 2.5` (hanya permukaan air): confidence SSR (edge fade x ray fade x facing) tipis, sekarang alpha * 2.5 sebelum dicampur dengan langit.
- Awan di pantulan air dipudarkan di dekat horizon (`WATER_CLOUD_REFL_Y0/Y1`): sinar yang keluar dekat horizon adalah tempat SSR kena (pohon, pantai); awan tidak dilukis di atasnya.

# Fix 106 (belum dikompilasi): hitam di refleksi air, fog bawah air terlalu pekat
- Hitam di sisi kolom air: normal diputar dengan `n.y < 0`; di sisi vertikal n.y ~ 0, tandanya acak, normal sering menghadap menjauhi kamera -> nDotV = 0 -> Fresnel 1 -> alpha 1
  tanpa isi refleksi (kelihatan langit `R.y` ~ 0 = nol) = hitam pekat. Sekarang normal selalu menghadap KAMERA (dot(n, dir) > 0 -> -n) di pass air dan specular.
- `waterReflVis` tidak lagi bergantung pada elevasi sinar (air jauh dekat horizon juga memantulkan nol -> hitam). Hanya sky light piksel, minimum `WATER_REFL_VIS_MIN 0.20`;
  di bawah horizon langit dijepit ke warna horizon (analyticReflSky).
- Underwater jauh pudar: `WATER_VIS_SCALE 0.55` (lib/water.glsl) mengalikan jarak di fog pandang (`waterFog`); 1.0 = koefisien Mirai penuh. Naikkan kalau terlalu jernih.

# Fix 107 (belum dikompilasi): alpha underwater = shader lama (fix 83)
- Alpha permukaan dari bawah: Fresnel dielektrik eksak air -> udara (`waterFresnelFromBelow`, 1.0 di luar sudut kritis) + tepi kerucut Snell lunak
  (`WATER_RIM_START 0.78`, sin^2 sudut bias), normal menghadap kamera dan diratakan sebagian. Rumus Mirai (fix 105) dan `WATER_SNELL_DIST` dihapus.
- Warna cermin (DeferredIndirectSpecular): fog medium ke arah PANTUL, diganti SSR menurut confidence (x INDIRECT_SSR_ALPHA_GAIN), dikali riak (`UW_RIPPLE 2.5`), lalu * alpha.
  Blend: dst * (1 - F) (DeferredWater) + cermin * F (specular), seperti pass air lama.
