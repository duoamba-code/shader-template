# Fix 33
- Deteksi kamera di dalam air: ditambah sinyal engine kedua (`CameraUnderwaterAndWaterSurfaceBiasAndFalloff.x > 0`, uniform yang dipakai volume pass Mirai),
  bendera `CameraIsUnderwater` dites `> 0.0` seperti pass air Mirai. Uniform baru ditambahkan di material DeferredMixedResolutionSurfaceRadiance dan DeferredWater.
  Tes fog lama tetap. `UW_FORCE 1` (lib/fog.glsl) memaksa mode underwater untuk uji; `UW_DETECT_DEBUG 1` kini punya tiga kotak (gabungan, bendera 1, bendera 2).
- Refraksi caustic dipisah dari cahaya caustic: gradien lembut dari pola (`waterCausticM`), tap lebih lebar (`CAUSTIC_BEND_OFFSET` 0.5), geser lebih kecil
  (`CAUSTIC_BEND_MAX` 0.17), disebar 3 tap (`CAUSTIC_BEND_SPREAD`), dan tidak lagi dikali mask matahari / bayangan / arah muka, jadi bagian bayangan ikut terbias.
- Belum dikompilasi.
