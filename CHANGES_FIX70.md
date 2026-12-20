# Fix 70: mirror / Fresnel air hanya ada di atas terrain, bukan di seluruh permukaan

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox). Keseimbangan `{}` `()` `#if/#endif` dicek dengan skrip.

## Penyebab
Mirror air (pass akhir) hanya dijalankan di cabang `seeThrough = ... && wdOk && depth < 1.0`, yaitu piksel air yang punya terrain / dasar DI BELAKANG air.
Piksel air yang tidak punya apa-apa di belakangnya (laut terbuka, melewati ujung terrain, lubang di antara pulau) jatuh ke cabang `else` yang hanya memberi warna medium air (`waterFogColor`):
tanpa Fresnel, tanpa SSR, tanpa langit / awan, tanpa kabut udara. Akibatnya permukaan air yang seharusnya satu bidang lurus hanya "terbentuk" di bagian yang berada di atas geometri dunia,
dan tepi geometri itu terlihat seperti digambar (garis antara air yang bermirror dan air yang tidak). Normal permukaan tidak terlibat; yang kurang adalah cakupan alpha (bobot Fresnel).

## Perbaikan (deferred_mixed_resolution.glsl)
- Blok mirror dipindahkan menjadi fungsi `waterMirror(outColor, uv0, waterSurfPos, pixelRay, surfDistOut, surfYAbs)` (isinya sama dengan fix 69).
- Cabang air tanpa dasar memanggil fungsi yang sama dengan warna medium air sebagai dasar, lalu `applyAerial` sepanjang jarak ke permukaan (kabut udara, seperti air yang punya dasar).
  Jadi setiap piksel yang `wdOk` (WaterDepth valid) mendapat Fresnel dan pantulan yang sama, ada atau tidak ada dasar di belakangnya.
- Pantulan SSR, langit, awan, `WM_F0 / WM_POW / WM_MAX` tidak berubah.

## Perlu dicek
- Air yang tidak mempunyai WaterDepth valid (`wdOk` false) tetap tidak dianggap air. Bila masih ada air tanpa mirror di jarak sangat jauh, kirim screenshot dengan `WATER_DEBUG 3` (R = WaterDepth valid, G = fallback bidang laut).
