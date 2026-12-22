# Fix 114 (di atas fix 113): air tenang + caustic tenang

Belum dikompilasi. Satu saklar, `WATER_CALM` (lib/water_classic.glsl):
- `WATER_CALM_WAVES` 0.0: tinggi gelombang x 0 = permukaan datar. Dipakai semua: normal G-buffer air (prepass), refraksi dari atas, cermin, jendela Snell. Naikkan (mis. 0.2) untuk riak halus.
- `WATER_CALM_SPEED` 0.35: kecepatan gelombang dan caustic x 0.35.
- `WATER_CALM_CAUSTIC` 0.45: kekuatan fokus caustic x 0.45 (garis lebih lembut, kontras lebih rendah).
`WATER_CALM 0` = gelombang dan caustic penuh seperti fix 113.
