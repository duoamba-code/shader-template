# Fix 261 (belum di-compile dengan albite, belum diuji di game)
- Bentuk awan dari awan_groundfog_voxel.html (peta gumpalan + Worley), dipanggang ke rand.png layer 5..9 (tools/buat_awan.py).
- 3 tahap tumbuh saat hujan (HTML 4), supaya tidak memakai kanal alfa.
- Parameter awan HTML: CLOUD_THICK 1600, STEP_MIN 40, MAXDIST 24000, tanpa sink / warp.
- Hujan: teduh() meredupkan matahari dan cahaya langit (RAIN_TEDUH_AMBIENT), awan bercak gelap, warna dunia memudar, ground fog ikut.
- Berkas cahaya tetap froxel. volumetrik() HTML tidak dipakai. Kenaikan eksposur HTML saat hujan tidak dipindah.
