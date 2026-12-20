# Fix 69: Fresnel mirror air, tepi pantulan jauh

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## Fresnel
Rumus mirror: `F = WM_F0 + (1 - WM_F0) * (1 - N.V)^WM_POW`, di atas normal gelombang yang sama. Tidak ada kode yang mengunci F ke 1; yang terjadi adalah kurvanya (fix 66) terlalu tinggi:
`WM_F0 0.2` + `WM_POW 3` = 20% pantulan walau menatap lurus ke bawah, ~45% di 20 derajat di atas air, ~65% di 10 derajat, dan hampir 100% di bawah 5 derajat. Itu membuat air tengah jarak terlihat seperti cermin penuh.
Sekarang `WM_F0 0.03`, `WM_POW 5.0` (Schlick), `WM_MAX 0.95`: ~3% menatap ke bawah, ~7% di 20 derajat, ~38% di 10 derajat, ~80% di 3 derajat, dan mendekati cermin hanya di dekat horizon.
Ubah `WM_F0` / `WM_POW` bila terlalu tipis (kurva fix 66 = 0.2 / 3.0). `WM_DEBUG 1`: R = confidence SSR, G = langit terlihat, B = Fresnel.

## Tepi pantulan jauh
Hit SSR jauh (> `WM_HIT_FAR0` 60 blok, hilang di `WM_HIT_FAR1` 160) memudar ke pantulan langit / kabut. Hit di jarak itu hanya beberapa piksel layar yang diperbesar: salinan tajam dinding pulau yang tampak "digambar".
