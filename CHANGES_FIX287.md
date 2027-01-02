# fix 287
- coldAir() (lib/atmosphere.glsl): langit, aerial, aerosol dan kabut tanah cenderung biru, menggelap halus di bawah horizon.
- Kabut tanah ditipiskan (0.012 -> 0.007, opacity 0.8 -> 0.55, jernih sampai 64 blok) dan memakai warna langit (GFOG_SKY_MERGE).
- Aerosol siang 0.0015 -> 0.0010, matahari rendah 0.0040 -> 0.0032.
