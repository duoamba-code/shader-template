# Fix 122 (belum dikompilasi)
- Langit = planetSky() HTML: ray march 10 langkah per piksel di ketinggian kamera (tabel atlas lama dibuang).
- Di bawah horizon tidak lagi dijepit / diisi warna horizon; sinar berhenti di tanah seperti HTML.
- Ketinggian: (Y - 62) x 24 m, minimum 50 m; di atas Y 320 1 blok = 100 m.
- Volumetric light tidak ditambahkan ke piksel langit (VOL_ON_SKY 0).
- Data transmitansi di rand.png sudah dicek identik dengan HTML.
