# Fix 252 (belum di-compile dengan albite, belum diuji di game)
- Refraksi jendela Snell (fix 249) dihapus.
- Fog air: puncak lobus Mie dibatasi (WATER_MIE_MU_MAX), pendar matahari tidak lagi tampak menembus benda.
- SSR: daerah isian lubang diakumulasi dengan frame lalu (SSR_GAP_HISTORY); hit penuh tidak berubah.
- GI: riwayat cepat diganti saat cahaya berubah; riwayat lebih panjang saat diam; cincin filter mengikuti noise.
