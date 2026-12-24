# Fix 175 (belum dikompilasi, belum diuji di game)
- POM tidak pernah aktif: common.glsl di-include setelah POM_ACTIVE dihitung. Sekarang di atas.
- Langit biru pekat di dekat penghalang matahari: bayangan berkas cahaya kini meredupkan lewat luminansi, maks 35%.
