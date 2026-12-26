# Fix 49: SSR magenta, Snell window tanpa refraksi, waktu gelombang Snell

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox). Urutan tes: build, air dari atas, blok mengkilap, lalu kamera di bawah air.

## 1. Refleksi magenta (SSR)
Dibandingkan dengan Mirai (`screen_space_reflection.glsl`, material tanpa `material.json` sendiri):
- Material `ScreenSpaceReflections` memakai json vanilla (7 buffer) seperti Mirai. `materials/ScreenSpaceReflections/material.json` dan `buffers/` (fix 48) dihapus:
  fix 48 menambah buffer ke-8 `WaterDepth`, padahal buffer itu milik `WaterExtinction`, bukan material SSR. Engine tidak mengikatnya di pass SSR,
  jadi `s_WaterDepth` terbaca sampah -> titik asal ray, permukaan sejarah (history) dan `isWater` salah.
- Shader SSR tidak lagi membaca `WaterDepth`. Titik asal = G-buffer (permukaan air ada di G-buffer dengan normal gelombang, sama seperti Mirai).
  Piksel air dikenali dari `data0.r == 0` (roughness 0 dan emissive 0, persis yang ditulis `water_prepass.glsl`).
- Semua warna di pass resolve dijaga tidak negatif / tidak NaN (`ssrPos`, `ssrInvTonemap` di-clamp, hasil clip history `max(.,0)`). Satu kanal hijau negatif
  dipotong menjadi 0 oleh `hdrLimit` di `sampleSSR`, itu persis tampilan magenta (R dan B ada, G = 0), lalu masuk lagi ke frame berikutnya lewat RasterColor.
- `sampleSSR` juga memotong kanal negatif.
- `SSR_DEBUG` di `lib/ssr_sample.glsl`: 1 = tampilkan confidence buffer SSR (abu), 2 = tampilkan warna refleksi. Kalau magenta masih ada, screenshot dua mode itu.

## 2. Snell window: scene asli, tanpa refraksi
- `window` sekarang hanya langit terbuka dilihat dari bawah. Tidak ada `refract` (arah bias), tidak ada fetch warp, tidak ada evaluasi langit + awan kedua.
- Di dalam kerucut: `calcSkyOrFogColor` + `applyClouds` biasa (sama seperti langit di atas air), difog hanya sepanjang jalur air.
- Terrain / bangunan di atas air tidak lagi dibiaskan: digambar di tempat aslinya oleh jalur terrain biasa (fog air hanya untuk kaki kamera -> permukaan, `uwThroughSurface`).
- Tepi kerucut (sudut kritis) tetap memudar mengikuti gelombang, di luarnya cermin (water pass).
- Define lama (`UW_REFRACT_ABOVE`, `UW_SNELL_REFRACT`, `UW_WARP_DIST`, `UW_MISS_SKY`, `SNELL_BEND_*`) ditandai tidak terpakai.

## 3. Gelombang Snell tidak bergerak
Pass akhir dan water pass memanggil `waveNormal(..., ViewPositionAndTime.w)`; jam itu tidak maju di pass deferred.
Sekarang `waterTime()` (jam yang sama dengan caustic dan sinar), di `deferred_mixed_resolution.glsl` dan `deferred_water.glsl` (jalur cermin dari bawah).
