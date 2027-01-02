# fix 288
- Mie matahari di langit dipisah: dibayangi awan (cloudAirLit) dan froxel (SKY_MIE_SHADOW, SKY_MIE_FROXEL).
- Awan menutup Mie secara mutlak; hanya tepi tipis meneruskan (CLOUD_MIE_SSS). CLOUD_SUN_PEAK_FADE 0, AER_ON_CLOUD 0.
- Awan lebih ringan: sampel berandil kecil memakai cahaya murah; noise bercak hanya dihitung saat hujan.
