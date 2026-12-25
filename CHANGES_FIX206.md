# Fix 206 (lolos compile pass akhir di Mesa, belum diuji di game). Dasar: fix 204, menggantikan fix 205
- Froxel hanya memberi bayangan (0..1) dan transmitansi; warna / terang dari shader. Tidak ada lagi pembagian lux, pemilih matahari / bulan 10 / 0.1, batas terang, penjaga warna.
- VOL_DUSK_KEEP 1.0, VOL_SHAFT_BOOST 1.2, baru VOL_ENGINE_G 0.75.
- Konsekuensi: hamburan lampu titik (obor) dari froxel tidak lagi ditampilkan sebagai warna sendiri.
