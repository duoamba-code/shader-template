# Rancangan volumetric fog (diterapkan di fix 127, lihat CHANGES_FIX127.md)

Beda dari rancangan: jangkauan berkas tetap 48 blok, mist lama dipertahankan dan diberi jadwal jam, bayangan gua belum ada.

Prinsip: satu logika cahaya dengan awan, tetapi loop terpisah (jangkauan dan ukuran langkah jauh berbeda).

## Lapisan
1. Dasar (analitik, 0 sampel): kabut eksponensial menurut ketinggian, menggantikan `atmMist`.
   Fungsi yang sama dipakai langit dan benda, jadi tetap menyambung.
2. Dekat (ray march, 8 langkah, maks. 96 blok): berkas cahaya dan gumpalan.
   Hanya menghitung SELISIH terhadap lapisan dasar (bayangan dan noise), supaya kabut tidak terhitung dua kali.
   Selisih dipudarkan ke nol di ujung jangkauan.

## Dipakai bersama dengan awan
- Warna matahari (`atmSunT`), ambient (`skyIrradiance`), fungsi fase.
- Jitter blue noise (`clBlue`) dan integrasi Beer-Lambert.
- `cloudSunTransmittance` di 1-2 titik per sinar saja (mahal, jangan tiap langkah).
- Urutan: benda -> kabut -> awan memakai jarak awan, berkas dikali `gCloudViewT`.

## Biaya
- Tanpa sampler baru: `s_ShadowCascades` dan `s_CausticsTexture` sudah terikat.
- Gabungkan `atmSunVis` (8 lookup) dengan `calcVolRays` (sampai 12) menjadi satu march 8 lookup.
- Noise gumpalan: 2D, 4 texelFetch per langkah. Jangan `clWorley` (8 fetch).
- Kualitas: LOW tanpa noise, MEDIUM 8 langkah + noise, HIGH 12 langkah.

## Kepadatan
- Jam: dari tinggi matahari (`SunDir.y`) dan sisi timur / barat (pagi lebih tebal).
- Hujan: `gWet`. Gua: perlu sinyal skylight kamera yang andal; belum dipastikan tersedia.

## Tahapan
1. Gabungkan march (tampilan sama, lebih ringan).
2. Ganti mist dengan height fog + jadwal jam.
3. Tambah noise dan bayangan awan, ukur FPS tiap tahap.
