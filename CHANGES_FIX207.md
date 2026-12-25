# Fix 207 (lolos compile GLES di Mesa, belum di albite, belum diuji di game)
- PopulateVolume sendiri (susunan Mirai): froxel hanya berisi bayangan dan kepadatan; warna dari pass akhir.
- Kepadatan froxel = kabut jarak (lib/haze.glsl); tidak tergantung pack/fogs atau lux engine.
- VolumetricsShadows tetap vanilla (temporal). VOL_SHAFT_BOOST 1.0.
- Hilang: hamburan lampu titik (obor), kabut volumetrik Nether / End dan air dari engine.
