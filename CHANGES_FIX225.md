# fix 225 (belum di-compile, belum diuji di game): SSPT halus, jauh, tidak lagi bercak
Gejala: GI / oklusi tampak sebagai bercak yang mengikuti bentuk tekstur; GI terbatas pada bercak itu; jangkauan pendek.

## Penyebab bercak
1. GI hanya dihitung / dipakai di piksel dengan roughness >= `SSPT_ROUGH_MIN` (0.8). Roughness berasal dari peta tekstur (PBR) dan bervariasi per piksel, jadi GI hanya menyala
   di piksel yang cukup kasar: bercak berbentuk peta roughness. Piksel lain tidak punya GI sama sekali.
2. Satu arah ACAK per texel; seed memakai jitter proyeksi (`u_proj`). Kalau jitter diam, pola noise beku: bercak statis yang tidak pernah merata oleh waktu.
3. Penyaring 3x3 memakai jarak 1.5 texel: melompati pola, jadi sebagian arah tidak pernah ikut.

## Perbaikan
- GI untuk SEMUA piksel non-air. Piksel yang lebih halus dari `SSPT_ROUGH_MIN` (yang masih SSR) meminjam GI dari texel GI sekitarnya lewat penyaring bilateral (depth + normal).
  Hasilnya halus di seluruh permukaan, tidak mengikuti peta roughness. `SSPT_ROUGH_MIN` 0.80 -> 0.60 (lebih banyak texel menjadi pelacak GI).
- Sinar berlapis (interleaved): blok 3x3 texel memakai 9 arah hemisfer berbobot cosinus yang tersebar rata (Fibonacci), diputar acak per blok; jitter frame hanya menambah putaran.
  Penyaring 3x3 geser (jarak 1 texel, bobot tengah lebih besar) selalu melihat kesembilan arah: 9 sinar per piksel tanpa noise putih, tidak bergantung pada jitter.
- Jarak jauh: `SSPT_DIST 24` blok (dulu 6), `SSPT_STEPS 16`, langkah kuadrat (rapat di dekat, renggang di jauh). Tebal benda membesar menurut jarak (`SSPT_THICK_GROW 0.12`
  x blok): hit jauh diterima lebih longgar. `SSPT_MAX_VIEW 96` blok. Bobot GI hampir penuh sampai sepertiga jangkauan lalu memudar (tanpa 1/d^2: permukaan luas jauh tetap memberi warna).
- Terasa: `SSPT_GI_STRENGTH 1.0` (rata-rata radiansi hit x albedo, tanpa pembagi lain), batas `SSPT_GI_MAX 3.0` x ambient piksel (dulu 1.0: terlalu menahan),
  oklusi `SSPT_AO_RADIUS 3.0` blok, `SSPT_AO_STRENGTH 0.7` (tetap dikali ambient ASLI piksel dari fix 224: tidak pernah menghitam).

## Biaya
- Penyaring 3x3 sekarang jalan untuk setiap piksel non-air (dulu hanya yang kasar). Pass SSR: 16 langkah x jarak jauh pada texel GI. Kalau FPS turun: `SSPT_STEPS 12`, `SSPT_DIST 16`.

## Memeriksa
- `SSPT_DEBUG 1` = GI mentah, `SSPT_DEBUG 2` = oklusi (putih = tertutup). Seharusnya gradasi halus, tanpa bentuk tekstur.
- Masih berbintik waktu diam: jitter proyeksi tidak ada. Pola 9 arah tetap menghaluskan; naikkan bobot tengah / tambahkan tap kalau perlu.
