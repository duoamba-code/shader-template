# fix 216 (belum di-compile dengan albite, belum diuji di game)
- Berkas cahaya: hamburan tunggal di debu dekat kamera (froxel kanal b), fase dua komponen, kekekalan energi.
- Debu lebih pekat di dalam ruangan (skylight kamera, CameraLightIntensity.y); ambient langit froxel dimatikan di dalam.
- Asumsi: VolumeScattering bawaan mengintegrasi kanal b seperti r/g; CameraLightIntensity.y = skylight di kamera.
- Setelan VOL_DUST_* di lib/water_light.glsl.
