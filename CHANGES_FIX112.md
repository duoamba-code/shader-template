# Fix 112 (di atas fix 111)

Belum dikompilasi.

`SSR_TEMPORAL_ENABLED 0` (screen_space_reflection.glsl): pass `SSRGetReflectedColor` tidak lagi memakai history (tanpa `s_PreviousReflectionBuffer`, tanpa reproyeksi piksel ke frame lalu,
tanpa statistik tetangga / clamp). Keluarannya hasil mentah frame ini. `1` = filter fix 110.
Yang tetap: warna di titik hit tetap diambil dari buffer warna frame sebelumnya (`RasterColor`) lewat reproyeksi titik hit, itu sumber warnanya, bukan akumulasi.
Sumber warna itu satu frame di belakang, jadi saat kamera bergerak cepat pantulan bisa terlambat satu frame.
