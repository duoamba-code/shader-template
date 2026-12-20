# Fix 74: air jauh magenta / "coak", dan fog underwater bocor ke darat
Belum dikompilasi. `WATER_BED_DEBUG` dikembalikan ke 0 (tampilan normal).

## 1. Air magenta (debug) = air "coak" (normal)
Magenta di build diagnostik = piksel yang mask-nya air tetapi `wdOk` (WaterDepth dipakai) salah, jadi tidak dianggap tembus: tanpa fog, refraksi, ekstingsi dan mirror air.
Pita itu ada di air jauh dan tepi pecah-pecah mengikuti tangga dasar air. Dugaan penyebab (tiga syarat yang terlalu ketat di jarak jauh):
- `waterDepthValid`: `wd < 0.9999` menolak semua permukaan di atas ratusan blok (kedalaman mendekati 1). Sekarang `< 0.999999` (hanya sky / clear yang ditolak), toleransi `6e-5` (pembulatan tekstur WaterDepth).
- `length(waterSurfPos) <= length(worldPos) + 0.01`: toleransi tetap 0.01 blok membuang permukaan di tiap anak tangga dasar = tepi "coak". Sekarang `* 1.003 + 0.6`.
- fallback bidang laut mensyaratkan `pixRay0.y < -0.01` (sinar hampir datar tidak lolos); sekarang `-WATER_HORIZON_MIN` seperti jalur utama.
- Baru: `WATER_NEIGHBOUR_SURFACE 1`. Air datar tanpa WaterDepth valid memakai tinggi permukaan dari texel WaterDepth valid di dekatnya (6 tap naik / turun layar), jadi tidak bergantung pada `WATER_SURFACE_Y`.
Kalau masih ada magenta: `WATER_BED_DEBUG 1` lagi dan kirim screenshot.

## 2. Fog dan efek underwater bocor ke darat
`UW_CLASSIFY_MIRAI` MENGGANTI hasil aturan permukaan / sky light dengan aturan mask saja. Mask air juga menutup dinding di atas air, jadi darat yang aturan lain sebut "di atas air" kembali
mendapat fog air sepanjang jaraknya (dan efek underwater lain: caustic, pergelapan, shaft). Sekarang aturan Mirai MENAMBAH (`||`), tidak mengganti.
