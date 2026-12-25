// fix 207: kabut dekat tanah. Dipakai kabut jarak (atmosphere.glsl) DAN froxel (populate_volume.glsl), jadi kepadatannya selalu sama.
#ifndef HAZE_INCLUDED
#define HAZE_INCLUDED
#define BLOCK_METERS 24.0
#define FOG_EXT_BASE 0.00018          // haze / aerosol dekat tanah, cerah (1/m; 0.00018 = jarak pandang ~22 km, 0 = persis HTML tanpa haze).
#define FOG_HEIGHT 600.0              // tinggi skala kabut hujan (m)
#define SEA_LEVEL_Y 62.0
#endif
