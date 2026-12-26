# Fix 65 — refraksi air satu sampel (gaya IterationT)
Belum dikompilasi.
- Raymarch refraksi (8-12 langkah + refine, 3 percobaan) dibuang. Gantinya: geser UV oleh kemiringan gelombang (view space xy) x kedalaman air (<= 1 blok) / jarak ke permukaan,
  satu fetch depth untuk bobot (di bawah dan di belakang permukaan, halus), lalu seluruh shading (warna, caustic, fog) memakai piksel hasil geseran.
- Memudar ke tepi layar (`REFRACT_EDGE`), jadi tidak ada tangga. Parameter: `REFRACT_STRENGTH`, `REFRACT_DEPTH`, `REFRACT_NEAR`, `REFRACT_BELOW`, `REFRACT_AMOUNT`.
- Snell window tidak diubah.
