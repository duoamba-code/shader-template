# Fix 73: build DIAGNOSTIK (bukan perbaikan)

Isi sama dengan fix 72 ditambah `WATER_BED_DEBUG 1` di `deferred_mixed_resolution.glsl` (set 0 untuk tampilan normal).
- hijau = piksel yang dilihat TEMBUS air; terang = dasar masih terlihat (transmisi Mirai exp(-0.2 * jalur)), gelap = sudah teredam
- magenta = piksel air yang TIDAK dianggap tembus (WaterDepth ditolak)
- warna normal di dalam area hijau = piksel itu bukan bagian pass ini (digambar pass lain setelahnya)
Belum dikompilasi.
