# fix 283
- Lapisan aerosol fisik (lib/haze.glsl: AER_*): Beer-Lambert, profil tinggi, redaman matahari, fase Mie dua lobus.
- Froxel diisi aerosol; di luar jangkauan froxel dihitung analitik (langit, benda, air).
- Pengaman atmGeoMu dipakai apa adanya; jalur langit di bawah horizon tidak memanjang.
