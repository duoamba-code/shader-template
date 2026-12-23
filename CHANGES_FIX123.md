# Fix 123
- Langit dan kabut benda memakai satu fungsi atmosMarch (planet, 24 m per blok, transmitansi tabel HTML).
- Bawah horizon di luar jarak render: laut virtual (Fresnel + warna dalam), dilihat lewat atmosfer yang sama.
- 22% terakhir jarak render dilebur ke langit / laut virtual (EDGE_FADE_*). Bagian ini bukan fisika.
- FOG_DENSITY (x4) dibuang; kepekatan aerosol sekarang MIE_HAZE (berlaku ke langit dan kabut).
- Volumetric light: warna matahari = transmitansi atmosfer, ditambahkan lagi ke langit (VOL_ON_SKY 1).
- Diuji: pustaka atmosfer / langit / awan lolos kompilasi GLSL ES; build shader penuh belum.
