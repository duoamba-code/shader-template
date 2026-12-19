# Fix 51: PBR magenta, jalur tanpa SSRTexture

Fix 50 (urutan buffer, SSR disimpan tonemapped) tidak menghilangkan magenta, jadi penyebabnya belum terbukti ada di deklarasi buffer.
- Blok PBR / blok mengkilap di `deferred_mixed_resolution.glsl` sekarang menelusuri refleksinya sendiri (`traceSSR`), warna hit = `s_DiffuseLighting` di titik hit + `applyAerial`.
  Tidak ada `s_SSRTexture`, tidak ada frame sebelumnya, tidak ada feedback. `SSR_PBR_FROM_BUFFER 1` mengembalikan jalur buffer.
- Pass air (`deferred_water.glsl`) tidak diubah: masih membaca `s_SSRTexture`.
- Cara membaca hasilnya: magenta hilang di blok PBR = penyebabnya jalur `SSRTexture` / pass SSR. Magenta tetap = bukan SSR; kirim screenshot + `SSR_DEBUG` tidak relevan lagi.
Belum dikompilasi.
