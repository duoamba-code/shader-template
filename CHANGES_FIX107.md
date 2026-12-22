
# Fix 108 (belum dikompilasi): permukaan air bawah air tidak lagi "fade" oleh SSR
- Cermin permukaan dari bawah (DeferredIndirectSpecular, `UW_MIRROR_IN_SPECULAR`) = fog arah pantul, diganti SSR dengan confidence x 2.5. Confidence SSR adalah tepi lembut yang berisik,
  dan warna SSR (frame sebelumnya) sudah di-fog oleh jarak kamera -> titik kena, bukan jalur cermin yang lebih panjang: di permukaan jauh (dekat horizon) hasilnya siluet gelap bertepi kotak setengah
  transparan di atas warna air, dengan gradasi (pita di screenshot).
- `UW_SSR_GAIN 1.0` (bawah air; dari atas `INDIRECT_SSR_ALPHA_GAIN 2.5` tetap) dan `UW_SSR_FOG 0.08`: bobot SSR dikali `exp(-jarak_permukaan * 0.08)`, jadi cermin jauh = warna air yang sama dengan sekitarnya,
  yang dekat tetap memantulkan dasar air. `UW_SSR_FOG 0` = perilaku fix 107, `UW_SSR_GAIN 0` = tanpa SSR sama sekali di bawah air.
