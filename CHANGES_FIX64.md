# Fix 64 — SSR air lebih jelas, refraksi tanpa tangga
Belum dikompilasi.
- Refleksi air: `WM_F0` 0.05, `WM_ROUGH` 0.06, `WM_GAIN` 1.4, `WM_MAX` 0.8 (pass akhir); `INDIRECT_WATER_SSR_BOOST` 1.6 untuk jalur engine.
- Temporal SSR (`screen_space_reflection.glsl`): bobot frame baru minimal `SSR_TEMPORAL_NEW` 0.75, clamp history `SSR_TEMPORAL_SIGMA` 1.0 -> lebih sedikit ghost / bercak.
- Refraksi: bend memudar halus ke tepi layar (`REFRACT_EDGE`), 3 percobaan (1 / 0.6 / 0.3) bukan 2 (0.45), langkah 12, refine 5. Tangga di pojok = tiga rezim (bend penuh, setengah, tidak ada) yang berpindah mendadak.
