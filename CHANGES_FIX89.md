# Fix 89 (di atas fix 88)
Belum dikompilasi / dites di game.

1. Deteksi air dari luar: fallback "bidang di atas dasar dari sky light" (fix 87) DIHAPUS di pass akhir dan pass air (`WATER_SEA_FALLBACK 0`). Dari luar, permukaan hanya texel WaterDepth asli. Tidak ada mask, sky light, atau tinggi.
2. Konfigurasi persis HTML:
   - gelombang: Gerstner `p*.15+(.012,.008)T` dan `p*.11+(.3,.7)-(.01,-.014)T`, gradien Voronoise `p*.1+(.01,.006)T` dan `p*.23+.4-(.012,-.009)T`, x0.06, uWG=uWV=0.8, T = waktu*1.05.
   - caustic: skala 0.16, dispersi 0.005, scroll 0.05 uv/s dengan arah tile HTML, warp 0, kontras 1.0, intensitas 1.05, pola sinar 1.0 (sebelumnya saya ubah ke 1.8 / 0.6 / 0.55 / 1.7).
3. Bawah air: `UW_SNELL_DEBUG 1` (lib/water_common.glsl) mewarnai Snell window: hijau = gelombang dari permukaan ASLI (WaterDepth), merah = tidak ada texel permukaan dari bawah (lookup arah pandang = tampilan "prosedural").

## Fix 90 (kunci dunia dengan posisi kamera)
Titik lookup Snell window = perpotongan ray dengan bidang absolut `UW_SURFACE_ABS_Y` (63): xz = kameraAbs.xz + ray.xz * (63 - kameraAbs.y) / ray.y. Naik/turun mengubah jarak ke bidang,
jadi skala pola berubah seperti permukaan nyata, bukan ikut player. Hanya jangkar pola (tidak mendeteksi, tidak mengubah fog). WaterDepth asli tetap dipakai bila valid.

## Fix 91 (cara Mirai, tanpa ketinggian apa pun)
Mirai tidak mencari permukaan: pass permukaan air (`DO_WATER_SURFACE_BUFFER_PASS`) menulis normal gelombang dari posisi mesh asli ke G-buffer, dan `deferred_water.glsl` membaca normal itu.
Snell window sekarang sama: normal = `s_Normal` di piksel itu (|y| dipakai untuk membalik sisi bawah), terkunci di permukaan asli karena memang normal mesh itu.
Dihapus: `UW_SURFACE_ABS_Y`, `UW_SURFACE_MIN_DIST`, lookup arah pandang, titik WaterDepth untuk gelombang. Texel tanpa normal permukaan (|y| < 0.5) = datar, seperti Mirai.
`UW_MIRROR_ORIGIN_DIST` 4 blok hanya titik awal trace cermin bila tidak ada titik WaterDepth. `UW_SNELL_DEBUG 1`: hijau = normal dari G-buffer, merah = tidak ada.
