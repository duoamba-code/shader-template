# Fix 54: POM melengkung, SSR tidak muncul

## POM melengkung
Geser parallax permukaan datar = `kedalaman * V.xy / V.n` adalah pemetaan proyektif: garis lurus tetap lurus. Yang membengkokkan adalah pengali kedalaman yang berubah
dari piksel ke piksel menurut sudut pandang: `smoothstep(POM_MIN_VN, POM_GRAZE_VN, vn)` (mulai memudar di cos 0.45) dan pemotongan `POM_MAX_SHIFT` 0.34 tile (aktif sudah di cos ~0.46).
Pada blok yang dekat, sudut pandang berubah banyak di satu sisi blok, jadi garis melengkung. Sekarang `POM_MIN_VN 0.05`, `POM_GRAZE_VN 0.18`, `POM_MAX_SHIFT 1.10`:
keduanya hanya bekerja di sudut benar-benar landai. Biaya: sudut landai memakai lebih banyak layer (dibatasi `POM_MAX_STEPS`).

## SSR tidak muncul
- `lib/ibl.glsl`: di Mirai `mix(ilight, ssr)` berada di dalam `if (iblParams.r > 0.0)`: bila IBL mati tidak ada refleksi sama sekali. Sekarang SSR di luar gerbang itu.
- `deferred_indirect_specular.glsl`: `INDIRECT_SSR_GATE 0` (SSRTexture selalu dibaca; pass SSR shader ini jalan terlepas dari flag engine `SSRParameters.r`). 1 = persis Mirai.
- `IBL_SCALE 0.25` (nilai Mirai) jadi define. Fresnel non-logam ~0.04, jadi refleksi memang tipis; naikkan bila terlalu samar.
- `INDIRECT_DEBUG 1`: warna di layar = R `SSRParameters.r > 0`, G `IBLParameters.r > 0`, B confidence `SSRTexture`. Bila tidak ada warna sama sekali, keluaran pass ini tidak dipakai engine
  (bukan masalah SSR). Bila R / G = 0 itu flag engine, dan B > 0 pada permukaan mengkilap = pass SSR menghasilkan data.
Belum dikompilasi.
