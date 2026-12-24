# Fix 164 (belum dikompilasi, belum diuji di game): perbaikan hujan fix 163
Lolos preprocessor (tanpa redefinisi / include hilang), kurung seimbang. Belum lewat compiler GLSL.

## Puddle putih pekat dan tepi keras: penyebabnya bug, bukan angka
- Dulu "genangan" = roughness < 0.35 DAN roughness asli >= 0.35 (pass indirect dan pbrCloudReflection). Setelah fix 163 membuat tanah basah lebih licin, SEMUA tanah basah
  ikut dianggap genangan: F0 0.20, pantulan penuh, tepi keras sesuai ambang roughness. Itu yang terlihat sebagai bidang putih rata di rumput dan tanah.
- Sekarang `applyRainWetness` menyimpan `gWetPuddle` (0..1, kontinu) dan `gWetFilm`; pass indirect dan pbrCloudReflection memakainya.
  F0 dan bobot pantulan genangan naik halus dengan `gWetPuddle` (pbrCloudReflection: bobot x smoothstep(0.10, 0.55, pk)), tepi tidak lagi memotong.
- `WET_PUDDLE_SOFT 0.18` (dulu 0.07): tepi fbm menyatu dengan tanah basah.
- Tanah basah biasa (bukan genangan) tidak lagi memulai march awan / trace pantulan (mahal di HP): pbrCloudReflection menolak permukaan yang kasar aslinya (bukan logam) kecuali genangan.

## Basah mempengaruhi PBR
- `WET_FILM_ROUGH 0.45` (dulu 0.65), `WET_FILM_DARK 0.72` (dulu 0.78), `WET_FILM_F0 0.06` (dulu 0.04) pada pass indirect: permukaan basah lebih gelap, licin, dan memantulkan langit lebih kuat.
- Belum: pantulan benda (SSR) pada tanah basah biasa. Pass SSR membaca roughness dari G-buffer (sebelum basah) dan di prepass SunColor belum terisi. Hanya genangan yang melacak pantulan benda.

## Langit kasar saat hujan
- Awan hujan dibuat lapisan merata yang halus (lib/clouds.glsl): erosi tepi, benjolan 3D dan variasi terang dikurangi `CLOUD_RAIN_SMOOTH 0.85` x hujan.
- Cahaya langsung pada awan sekarang `rainSunTrans(gWet)` (sama dengan tanah; dulu masih 25% sehingga awan bersorot kasar), cahaya langit awan x `CLOUD_RAIN_AMBIENT 0.45`.
  Dulu awan hujan memakai ambient penuh sedangkan langit dan tanah sudah digelapkan: awan lebih terang dari langit dan ikut terpantul di genangan.
- Awan jauh larut ke kabut lebih cepat saat hujan (`CLOUD_AIR_RAIN 12`), supaya tepi lapisan awan di horizon tidak terlihat sebagai garis lengkung.

## Kabut belum terlihat
- Penyebab: tinggi skala kabut `FOG_HEIGHT 600 m` = hanya 25 blok. Kamera 40 blok di atas laut sudah tinggal ~20% kepekatan, bukit hampir tanpa kabut.
  `fogHeightM()`: saat hujan skala x `FOG_HEIGHT_RAIN_MUL 10` (250 blok), dipakai kabut aerial / langit dan berkas volumetrik.
- Warna kabut hujan sekarang lebih terang dari langit: `RAIN_FOG_DIM 0.62` (`atmRainFog`), langit tetap `RAIN_SKY_DIM 0.32`. Kabut berwarna gelap tidak terlihat di atas adegan gelap; referensi memakai putih kelabu.
- `FOG_EXT_RAIN 0.0035` tidak diubah.
