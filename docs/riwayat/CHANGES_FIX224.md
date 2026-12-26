# fix 224 (belum di-compile, belum diuji di game): efek gelap aneh dari SSPT (GI + oklusi, fix 222)
Gejala: garis / bercak gelap di tekstur (tepi blok, celah, sekeliling daun dan rumput), terbatas piksel (pola putus-putus).

## Penyebab
1. Jangkauan oklusi terlalu panjang: `SSPT_DIST 8` blok dengan oklusi PENUH sampai 4 blok. Setiap dinding di dekatnya = gelap penuh; tepi dan celah menjadi hitam.
2. Pengurangan oklusi memakai perkiraan ambient kasar (`skyIrradiance(gLig) x skyLightmap^2`), bukan ambient asli piksel. Tanpa hemisfer (sisi samping lebih gelap dari atas),
   tanpa rasio hujan / malam, tanpa AO vanilla: bisa LEBIH BESAR dari ambient yang ada, hasilnya kurang dari 0 = hitam.
3. Ketebalan `SSPT_THICK 1.0` blok dari depth buffer: benda tipis (daun, rumput) dianggap padat di belakangnya: halo gelap di sekeliling.
4. Penyaring spasial `fetchSSPT` memakai bobot depth saja. Di sambungan blok depth bersambung tetapi normal berbeda: oklusi bocor lewat tepi (garis putus-putus gelap).
5. GI penuh (`SSPT_GI_STRENGTH 1.0`) dari warna hit sampai 8 blok: titik terang di celah.

## Perbaikan
- Oklusi hanya dari hit dekat: `SSPT_AO_RADIUS 1.5` (penuh sampai ~0.4 blok, hilang di 1.5). GI tetap sampai `SSPT_DIST 6.0` tetapi memudar menurut jarak (bobot di z, dipakai di pass warna SSR).
- Oklusi mengurangi ambient ASLI piksel (rumus `calcSkyAmbientOverworld`: hemisfer, `skyLightmap^2`, `SKY_AMBIENT_MULTIPLIER`, AO vanilla, lewat `calcBaseLighting` jadi ikut hujan / malam)
  dikali `SSPT_AO_STRENGTH 0.6`: tidak mungkin melebihi ambient yang ada, tidak ada piksel hitam.
- GI dibatasi: `SSPT_GI_STRENGTH 0.5` dan paling besar `SSPT_GI_MAX 1.0` x ambient piksel itu.
- `SSPT_THICK 0.5` (dulu 1.0).
- `fetchSSPT`: bobot normal (dot^16) di samping depth, oklusi tidak lagi bocor di sambungan blok.

## Cara memeriksa dan menyetel
- `SSPT_DEBUG 2` (common.glsl) = tampilkan oklusi mentah (putih = tertutup). Seharusnya hanya di sudut dalam / kolong, bukan di setiap tepi.
- Masih terlalu gelap: turunkan `SSPT_AO_STRENGTH` atau `SSPT_AO_RADIUS`. Masih berbintik: naikkan `SSPT_STEPS`, atau `SSPT_ENABLED 0` untuk mematikan GI / oklusi sepenuhnya.
- Bobot GI disimpan di komponen z texel SSPT. Kalau format buffer SSR tidak menyimpan z, GI jadi nol (oklusi tetap jalan).
