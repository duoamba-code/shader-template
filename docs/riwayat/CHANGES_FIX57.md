# Fix 57: SSR anti lubang, anti banding, uniform engine dipakai

Material `ScreenSpaceReflections` / `DeferredIndirectSpecular` identik dengan Mirai (binding sama). Isi pass tetap buatan pack ini; opsi "mode Mirai" yang sempat dibuat dihapus.

## Uniform engine (semua punya cadangan: uniform kosong / tidak terikat tidak mematikan SSR)
- `SSRRoughnessCutoffParams`: x = batas kekasaran (di atasnya tidak memantul), y = awal fade. Menggantikan `SSR_ROUGH_START/END`.
- `SSRRayMarchingParams.w`: langkah binary refine. `SSRTemporalAccumulationParams.a`: bobot frame baru. `CameraData`: far plane membatasi panjang sinar.
  `ScreenSize.xy`: ukuran piksel target SSR untuk stride.
- `SSRFadingParamsAndThickness` tidak dipakai (arti komponennya tidak terdokumentasi; Mirai juga tidak memakainya).

## Anti lubang
- Langkah sinar tumbuh (`SSR_STEP_GROWTH`): halus di dekat permukaan, kasar di jauh. Stride konstan melompati benda tipis.
- Pass warna: piksel tanpa hit mengambil warna tetangga yang melihat permukaan yang sama (selisih kedalaman <= 2 % + 0.15 blok), 3x3 lalu cincin 2 piksel. Di dalam pantulan
  confidence tetap tinggi, di tepinya turun (`SSR_FILL_CONF`). Pantulan permukaan lain tidak bocor masuk.
- Pass warna hanya membaca buffer yang dipakai pass itu di Mirai (InputTexture, GbufferDepth, RasterColor, PreviousReflectionBuffer): tidak lagi membaca roughness / normal.

## Anti banding
- Langkah pertama digeser per piksel (`ssrNoise`, pola tetap) dan ukuran langkah tidak konstan: tidak ada garis berundak sejajar. Filter 3x3 + akumulasi temporal meratakan sisanya.
Belum dikompilasi.
