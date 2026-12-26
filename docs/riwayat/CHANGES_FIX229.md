# Fix 229 (belum dikompilasi, belum diuji di game)
- Ghosting GI: history ditolak kalau jarak beda; bobot frame baru saat bergerak 0.35 -> 0.80.
- Bocor: hit di luar layar frame lalu, muka belakang, dan tangan diabaikan; tebal hit 0.5+0.12t -> 0.35+0.04t.
- GI: STRENGTH 3.5->2.0, SATURATION 1.5->1.1, LIMIT 2.0->1.0.
- Filter GI memakai jarak bidang dalam blok.
- Bukan logam roughness 0.22..0.42: SSR memudar; pantulan langit kering diredam.
