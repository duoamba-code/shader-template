# Fix 182 (belum dikompilasi dengan albite, belum diuji di game)
- Vol light menyala lagi (VOL_ENABLED 1).
- PopulateVolume ditimpa: hanya media udara, supaya warna biru air tidak bocor. VolumetricsShadows tetap vanilla.
- Komposit tidak lagi mengonversi lux. Slot buffer = vanilla (Fix 179).
- Sertakan PopulateVolume.material.bin yang baru di mcpack. JANGAN sertakan VolumetricsShadows.material.bin.
