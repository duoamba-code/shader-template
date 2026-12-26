# Fix 129: garis horizon + warna pucat

- `sky_view.glsl`: di bawah horizon memakai warna horizon (tanah virtual hanya di ketinggian luar angkasa).
- Kabut: `MIST_DENSITY` setengah, jadwal jam dikurangi, `AERIAL_SCALE` 0.45 untuk benda.
- `EDGE_FADE_START` 0.74.
- Tonemap: saturasi 1.18, kontras 1.07, eksposur 0.9.

Belum dikompilasi.
