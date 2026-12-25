# Fix 186 (belum dikompilasi, belum diuji di game): kabut dobel saat masuk hujan
Gejala: saat hujan mulai, layar memutih sampai hampir menyilaukan (bertekstur hijau pucat, dengan garis tepi gelap di sekeliling pohon / bangunan),
lalu mereda menjadi kabut hujan yang terlihat aneh.

## Penyebab (dari kode)
- Pass akhir (deferred_mixed_resolution.glsl) menumpuk DUA kabut hujan:
  1. kabut hujan pack: `rainFogAmount` (1 - e^(-0.006 x blok))^2, maks 0.85, warna `rainFogColor` (abu-abu netral);
  2. froxel volumetrik ENGINE (vol light), yang di cuaca hujan membawa kabut hujan engine sendiri: transmitansi `a` dikalikan ke warna, hamburan `rgb` ditambahkan x `VOL_SHAFT_BOOST 3.0`.
  Hamburan froxel berwarna kabut / bioma engine (hijau pucat), bukan abu-abu pack: itu warna hijau di screenshot. Kepekatan engine naik mengikuti cuaca, jadi
  paling tebal di awal hujan dan mereda sesudahnya (riwayat temporal froxel), cocok dengan "bablas lalu pudar".
- Garis tepi gelap = `froxelSharp` (fix 183, Catmull-Rom x `VOL_FROXEL_SHARP 1.5`) pada volume yang sangat pekat: nilai grid froxel kasar berbeda jauh antar sel,
  Catmull-Rom melampaui nilainya di siluet (overshoot), hasilnya garis gelap di sekeliling benda.

## Perbaikan
- `VOL_RAIN_FADE_END 0.20` (common.glsl): froxel engine dipudarkan sampai mati saat nilai hujan engine (1 - SunColor.r) naik dari 0.01 sampai 0.20
  (jauh sebelum RAIN_START 0.08 .. RAIN_FULL 0.60 selesai, sebab froxel engine ikut naik dari awal). Dipakai di: keberadaan froxel (`froxelData`, jadi tidak dibaca),
  pengali hamburan, transmitansi, dan `VOL_AERIAL_SUN` (sisa pendar matahari kabut jarak kembali penuh bila froxel mati). 0 = seperti fix 185.
- Hujan sekarang hanya memakai satu kabut: kabut hujan pack. Berkas cahaya (froxel) tidak ada di hujan (matahari memang sudah tidak ada).
- `froxelSharp`: penajaman dikali smoothstep(0.30, 0.85, transmitansi): di volume pekat (kabut bioma / rawa juga) penajaman mati, tidak ada garis tepi gelap.
