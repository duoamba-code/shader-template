# Fix 240 (belum dikompilasi, belum diuji di game)
- Warna fog air dihitung dari cahaya langit (UW_SKY_COLOR, UW_TINT_DEPTH); terang tidak berubah.
- Refraksi kembali satu sampel (REFRACT_BLUR 0).
- Blur bawah air menurut jarak (UW_BLUR_*), 16 tap, hanya saat kamera di air.
