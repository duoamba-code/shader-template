# Fix 187 (belum dikompilasi, belum diuji di game): tampilan hujan menuju referensi
Referensi: (1) jalan kota berawan badai: langit gelap berbentuk, tanah basah mengilap, lampu menonjol, kabut jauh abu-abu;
(2) rawa berkabut: putih kelabu terang di kejauhan, air gelap memantul, riak cincin.
Hanya nilai (tanpa logika baru), jadi mudah dikembalikan. Format: nama  lama -> baru.

## Langit dan kabut: atas gelap, horizon terang
- RAIN_ZENITH_LIGHT 0.46 -> 0.34, RAIN_HORIZON_LIGHT 0.62 -> 0.80   (gradasi gelap di atas, kabut putih kelabu di horizon; benda jauh larut ke horizon terang seperti referensi 2)
- RAIN_CLOUD_DETAIL 0.65 -> 0.85                                    (lebih banyak bentuk awan tersisa di langit atas)
- CLOUD_RAIN_SMOOTH 0.70 -> 0.45, CLOUD_RAIN_AMBIENT 0.95 -> 0.75    (awan hujan lebih bertekstur dan lebih gelap, seperti referensi 1)
- RAIN_NEAR_FOG_DENSITY 0.006 -> 0.0085, RAIN_NEAR_FOG_MAX 0.85 -> 0.92
  (jernih sampai ~15 blok (1.6%), 7% di 32 blok, 19% di 64, 50% di 128, tertinggi 92%)

## Terang dan kontras
- RAIN_AMBIENT_MIN 1.0 -> 0.70 (tanah lebih gelap dari langit), AE_RAIN_BIAS 0.75 -> 0.62 (gambar lebih redup: lampu dan emisif menonjol), RAIN_POST_DESAT 0.18 -> 0.12 (warna tidak terlalu pucat).

## Basah dan genangan
- WET_FILM_DARK 0.78 -> 0.66, WET_FILM_ROUGH 0.45 -> 0.32, WET_FILM_F0 0.06 -> 0.07, WET_FILM_F_MAX 0.30 -> 0.45, WET_GLOSS 0.25 -> 0.45 (tanah basah gelap dan berkilap, pantulan di sudut landai seperti paving referensi 1)
- WET_PUDDLE_DARK 0.55 -> 0.45, WET_PUDDLE_F_MAX 0.70 -> 0.80, WET_PUDDLE_LEVEL 0.47 -> 0.46 (sedikit lebih banyak genangan)
- RAIN_RIPPLE_STRENGTH 0.35 -> 0.60 (cincin riak lebih terlihat, referensi 2)
- Air saat hujan: WATER_RAIN_F0 0.06 -> 0.08, WATER_RAIN_DIM 0.80 -> 0.70 (lebih gelap, cermin kuat)

## Cara menyetel cepat
- Terlalu gelap: AE_RAIN_BIAS naik (0.75), RAIN_AMBIENT_MIN naik (1.0 = dulu).
- Kabut kurang / berlebih: RAIN_NEAR_FOG_DENSITY (0.006 .. 0.012), RAIN_NEAR_FOG_MAX.
- Langit terlalu rata / terlalu kasar: CLOUD_RAIN_SMOOTH (0.7 halus .. 0.3 kasar).
