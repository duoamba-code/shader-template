# Fix 124
- Bawah horizon: pantulan cermin dibuang; permukaan virtual sekarang Lambert (GROUND_ALBEDO 0.10).
- Bulatan matahari menembus benda: hamburan matahari di depan benda dikali visibilitas shadow map x transmitansi awan.
- Awan: jam cadangan dari posisi matahari (1 putaran per hari), bentuk dan butiran noise ikut berubah.
- Diuji: pustaka atmosfer / awan / volumetric lolos kompilasi GLSL ES; build penuh dan tes game belum.
