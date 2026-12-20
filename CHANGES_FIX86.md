# Fix 86 (di atas fix 85): deteksi air tanpa tinggi, satu syarat untuk cermin

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## Penyebab
1. Garis horizontal yang ikut pemain (gambar 2): pass akhir hanya menganggap piksel sebagai air bila `waterSurfPos.y < 0` (permukaan DI BAWAH kamera) dan ray ke dasar menunjuk ke bawah
   (`WATER_HORIZON_MIN`); pass air memakai `worldPos.y < 0` dan `viewDir.y < -0.0002`. Sisi air yang lebih tinggi dari mata (kolom air, air terjun) tidak dikenali di bawah / di atas tinggi kamera
   secara berbeda: di bawah garis mata dapat fog + refraksi + SSR, di atasnya tidak.
2. SSR ketimpa refleksi saat sejajar air, dan kembali seperti gambar 1 di ujung dunia: syarat "pass akhir menggambar cermin" dan "pass air melewatkan cermin" berbeda (tinggi, arah ray ke dasar vs ke permukaan,
   sea fallback dengan mask yang pass air tidak punya). Di sekitar garis horizon dan tepi jarak kedua syarat sering tidak cocok: dua cermin bertumpuk (langit pass air di atas SSR) atau tidak ada sama sekali.
   Selain itu `waterDepthValid` menolak texel dengan depth >= 0.9999, yaitu laut yang jauh.

## Perbaikan
- Pass akhir: air = texel WaterDepth yang valid DAN di depan dasar (uji dunia, `WATER_SURF_TOL_*`). Tidak ada uji tinggi, tidak ada uji arah ray. `wdReal` = tepat himpunan itu.
- Cermin (SSR + langit + awan) digambar pass akhir hanya untuk `wdReal` (di atas dasar dan laut terbuka tanpa dasar). Pass air: `finalMirrors = wdOk`, syarat yang sama, tanpa tinggi.
  Dua himpunan itu saling lepas dan lengkap: tidak ada piksel dengan dua cermin atau tanpa cermin.
- Sea fallback (tanpa WaterDepth, mask + kedalaman sky light) di pass akhir hanya memberi fog + refraksi; cerminnya dari pass air (langit saja, tanpa SSR). Bidang dari fallback harus ada DI DEPAN dasar sepanjang ray
  (`0 < t < jarak dasar`), bukan "di bawah kamera".
- `waterDepthValid`: batas jauh 0.9999 -> 0.99999 (laut di ujung dunia punya permukaan).
Kamera di bawah air tidak berubah.
