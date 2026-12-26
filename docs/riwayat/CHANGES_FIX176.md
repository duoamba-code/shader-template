# Fix 176 (belum dikompilasi dengan albite, belum diuji di game)
- Berkas cahaya hanya dari froxel PopulateVolume (VolumetricsShadows vanilla, temporal).
- Volumetric Light game mati = tidak ada berkas, termasuk berkas awan. Kabut jarak biasa tetap ada.
- VOL_FALLBACK 0 (common.glsl). Set 1 kalau berkas hilang padahal setting menyala (froxel kosong, lihat fix 169).
- NaN / Inf dibuang di PopulateVolume, pembacaan froxel, dan komposit.
- Belum diubah: berkas bawah air (waterRays) tidak mengikuti setting.
