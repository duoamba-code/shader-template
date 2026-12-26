
# Fix 108 (belum dikompilasi): permukaan air bawah air tidak lagi "fade" oleh SSR
- Cermin permukaan dari bawah (DeferredIndirectSpecular, `UW_MIRROR_IN_SPECULAR`) = fog arah pantul, diganti SSR dengan confidence x 2.5. Confidence SSR adalah tepi lembut yang berisik,
  dan warna SSR (frame sebelumnya) sudah di-fog oleh jarak kamera -> titik kena, bukan jalur cermin yang lebih panjang: di permukaan jauh (dekat horizon) hasilnya siluet gelap bertepi kotak setengah
  transparan di atas warna air, dengan gradasi (pita di screenshot).
- `UW_SSR_GAIN 1.0` (bawah air; dari atas `INDIRECT_SSR_ALPHA_GAIN 2.5` tetap) dan `UW_SSR_FOG 0.08`: bobot SSR dikali `exp(-jarak_permukaan * 0.08)`, jadi cermin jauh = warna air yang sama dengan sekitarnya,
  yang dekat tetap memantulkan dasar air. `UW_SSR_FOG 0` = perilaku fix 107, `UW_SSR_GAIN 0` = tanpa SSR sama sekali di bawah air.

# Fix 109 (belum dikompilasi): fix 108 dibatalkan, SSR cermin bawah air mengikuti Fresnel
- Fix 108 (`UW_SSR_GAIN 1.0`, `UW_SSR_FOG 0.08`) menurunkan SSR menurut jarak = cermin melemah ke arah horizon, kebalikan Fresnel. Dibatalkan: `UW_SSR_GAIN 2.5`, `UW_SSR_FOG 0`.
- Baru `UW_SSR_GRAZE 2.0`: bobot SSR * (1 + (1 - elevasi sinar) * 2): x1 melihat ke atas, x3 di horizon. Rumus Fresnel air -> udara sendiri (`waterFresnelFromBelow`) diperiksa dan BENAR (1.0 di sudut datar).
- `UW_SURF_DEBUG` (lib/water.glsl): 1 = alpha a sebagai abu-abu, 2 = confidence SSR, 3 = bobot SSR yang dipakai. Permukaan dari bawah hanya menampilkan abu-abu itu.

- Fix 109b: `UW_SURF_DEBUG` 4 = warna cermin pada alpha 1, 5 = warna SSR mentah di piksel yang kena. Default tetap 0.
