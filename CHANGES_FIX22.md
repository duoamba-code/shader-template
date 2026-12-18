# Fix 22 — permukaan air punya depth sendiri

Belum dikompilasi. Build dulu; kalau ada error / layar magenta, kirim lognya.

- Engine punya buffer `WaterDepth` (kedalaman PERMUKAAN air, dipakai pass `WaterExtinction`). Dulu ia pernah ditambahkan ke material
  di slot 8 dan 9, yang sudah dipakai `ScatteringBuffer` / `ShadowCascades` (itu sebabnya magenta, lalu dibuang). Sekarang dipasang di slot kosong:
  `DeferredWater` slot 17, `SurfaceRadiance` slot 16 (`src/vanilla/*.material.json`).
- `deferred_water.glsl`: posisi piksel air = titik permukaan dari `WaterDepth`, bukan lagi perpotongan dengan bidang laut `WATER_SURFACE_Y`.
  Laut, kolam gua, danau gunung, dan air terjun diukur di tempatnya masing-masing. Dari bawah air, trace cermin mulai dari permukaan asli,
  jadi pembatas `alpha *= UW_TERRAIN_MIRROR * confidence` hanya dipakai di fallback.
- `deferred_mixed_resolution.glsl`: bidang caustic (`cauPlane`) dan bidang lookup gelombang Snell window memakai tinggi permukaan per piksel.
- `WATER_SURFACE_Y` tinggal fallback bila `WaterDepth` tidak valid di piksel itu (`waterDepthValid`, water_common.glsl). `WATER_DEPTH_ENABLED 0` mematikan semuanya.
- `WATER_DEBUG 3`: R = WaterDepth valid, G = fallback bidang laut dipakai. Air harus merah (bukan kuning/hijau) di mana-mana.
- Belum diubah: sinar volumetrik bawah air (`lib/volumetric_rays.glsl`) masih memakai `WATER_SURFACE_Y` untuk lookup caustic di dalam march.
