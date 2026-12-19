# Fix 55: POM timbul keluar, SSR lebih terlihat

## POM keluar (`POM_OUTWARD 1.0`, lib/materials.glsl)
Dulu: sinar mulai di bidang blok dan turun, permukaan hanya bisa MASUK ke blok (menyusut). Sekarang sinar mulai satu geseran penuh lebih awal (`localF -= dTot * POM_OUTWARD`):
ia masuk ke volume di puncak relief yang tingginya `POM_DEPTH` di atas permukaan blok dan turun sampai bidang blok. Putih (depth 0) = titik tertinggi, depth 1 = di bidang blok.
Pencarian linear, refine, bayangan sendiri dan normal relief memakai titik awal yang sama. 0 = cara lama, 0.5 = setengah-setengah. Siluet blok tetap kotak (tidak ada geometri baru).

## SSR
- `IBL_SCALE` 0.25 (Mirai) -> 1.0: refleksi = F * warna yang dipantulkan. Pada 0.25 dan F 0.04 - 0.14 (non logam, air) refleksinya hanya beberapa persen gambar.
- Pass SSR sekarang mengalikan confidence dengan smoothness (non air), seperti `calcRoughnessFading` Mirai. Sebelumnya permukaan kasar mendapat gambar SSR penuh dan probe langit tidak pernah dipakai.
- `INDIRECT_DEBUG 2`: gambar SSR saja (tanpa Fresnel). Terang di blok mengkilap = pass SSR menghasilkan hit; gelap total = pass SSR tidak menghasilkan data (confidence 0).
