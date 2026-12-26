# Fix 121 (belum dikompilasi)
- Sorot memanjang: di bawah horizon fase hamburan dihitung dari arah asli (sebelumnya warna horizon ditarik lurus ke bawah).
- Garis underwater: kedalaman minimum dipakai untuk semua arah, bukan hanya sinar ke atas.
- Hujan: nilai < RAIN_START (0.15) dianggap cerah untuk langit, kabut, awan.
- Kabut jarak: physically based (udara + lapisan kabut hujan), 24 m per blok x FOG_DENSITY 4.
- Awan: CLOUD_SUN 2.6, ambient fisik, coverage 0.26, tepi lebih halus.
