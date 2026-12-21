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
