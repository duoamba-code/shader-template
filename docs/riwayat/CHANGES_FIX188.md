# Fix 188 (belum dikompilasi, belum diuji di game): basah konsisten, satu jalur gelap, pantulan saat basah penuh

## Logika ganda yang dibuang
- Gelap dikalikan 3 kali (WET_FILM_DARK, WET_PUDDLE_DARK, WET_METAL_DARK) -> satu pangkat warna.
- WET_GLOSS membuat tanah basah dianggap genangan, sehingga Fresnel film di pass indirect dinolkan (kode mati) dan
  pantulannya sekuat genangan. Sekarang dipisah: gWetPool (genangan) dan gWetPuddle (bobot pantulan).
- Normal diratakan setelah riak (riak ikut teredam). Sekarang diratakan dulu, baru riak.
- Pass indirect dan pass akhir memakai pembagi yang sama (wetReflShare) dan gerbang skylight yang sama (wetSkyGate).
- Pass indirect hanya mengurangi pantulan kalau pass akhir memang menggambarnya (PBR_CLOUD_REFL pindah ke common.glsl).

## Perilaku
- Atas 100%, dinding 70%, bawah 0%.
- Lapisan air saat hujan > 0.45: tanah datar memantulkan SSR dan awan, roughness menuju 0.10.
- Normal map rata mengikuti film^4.

## Setelan (common.glsl)
- Terlalu gelap: WET_FILM_DARK_POW turun. Terlalu cermin: WET_MIRROR 0.4. Berat di HP: WET_MIRROR 0 (hanya genangan).
