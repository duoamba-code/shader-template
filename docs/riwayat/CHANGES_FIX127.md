# Fix 127: volumetric fog + optimasi

- Kabut mengikuti jam: `MIST_MORNING`, `MIST_EVENING`, `MIST_NIGHT` (analitik, tanpa sampel).
- Satu march shadow map untuk berkas cahaya dan visibilitas matahari: maks. 9 sampel (dulu sampai 20).
- Berkas dilewati jika sumbangannya tidak terlihat (`VOL_SKIP`).
- Gumpalan kabut dari noise 2D, hanya pada sampel yang terang (`VOL_CLUMP`, 0 = mati).
- Awan: kolom kosong dilompati (`CLOUD_EMPTY_SKIP`), 1 sampel cahaya di balik awan tebal, berkas awan 4 sampel.
- `cloudSunTransmittance` di kamera dihitung sekali per piksel.
- Tanpa sampler baru. Belum dikompilasi.

Jika tepi awan bergaris / hilang: `CLOUD_EMPTY_SKIP` 2.0 atau 1.0.
