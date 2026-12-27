# Fix 247 (belum dikompilasi, belum diuji di game)
- Refraksi: geseran diperkecil (bukan dibatalkan) bila sampel ditolak; REFRACT_EDGE 0.05; air dangkal tetap bergeser.
- GI: spiral lebar SSPT_SPREAD, history lebih lama, kekuatan 2.2 -> 1.8; sky bounce hanya di luar (0.65..0.95).
- Kaca: pantulan langit hanya bila sky light 0.88..0.98. SSR kaca belum ada.
