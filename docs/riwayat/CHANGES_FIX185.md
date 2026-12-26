# Fix 185 (menggantikan fix184) (belum dikompilasi, belum diuji di game): kebocoran air di froxel
- water_prepass.glsl, pass DepthAndNormal: menulis 0.0 sebagai kedalaman muka air. Sekarang sama dengan vanilla 26.70
  (kedalaman log dalam koordinat froxel). Ini pengaman yang dipakai PopulateVolume vanilla.
- Tidak ada perubahan lain dari fix 183; volumetrik air di fog TIDAK dinolkan.
