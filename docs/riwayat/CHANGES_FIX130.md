# Fix 130: langit kembali seperti Atmosfer_LUT.html

- `atmosphere.glsl`, `sky_view.glsl`, `color_post_processing.glsl` dikembalikan ke fix125
  (membatalkan perubahan langit / kabut / warna dari fix 126-129).
- `MIST_DENSITY 0` (HTML tidak punya mist), `GROUND_ALBEDO 0` (tanah hitam seperti HTML).
- `VOL_ON_SKY 0`: berkas volumetrik tidak ditambahkan ke langit.
- Tetap ada: march gabungan, optimasi awan, refleksi PBR (fix 127-128).

Belum dikompilasi.
