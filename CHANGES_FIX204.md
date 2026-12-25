# Fix 204 (lolos compile pass akhir di Mesa, belum di albite, belum diuji di game)
Kabut analitik dan froxel disatukan: kabut dekat tanah sejauh jangkauan froxel hanya dari froxel (lib/atmosphere.glsl gHazeOwn); sisanya analitik.
- pack/fogs: bioma umum max_density x scattering = 0.0036, habis di Y 128 (dulu 256).
- VOL_SHAFT_BOOST 3.5 -> 1.3, VOL_AERIAL_SUN 0.15 -> 0.6.
