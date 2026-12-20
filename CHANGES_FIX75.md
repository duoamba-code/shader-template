# Fix 75: underwater: langit jadi sky biasa, garis pemotong di horizon
Belum dikompilasi.

Dibandingkan dengan fix 47 (yang diperiksa): blok klasifikasi darat / air underwater identik, kecuali perubahan fix 74 (aturan Mirai ditambah `||`). Jadi garis itu bukan regresi klasifikasi;
ia berasal dari dua hal di cabang `window` / jalur permukaan.

1. Langit teal: `window` hanya menampilkan sky di dalam kerucut Snell; di luar sudut kritis (sin2t >= 1) langit diganti `waterFogColor` (pantulan total), dan kamera yang menatap datar
   melihat seluruh langit di luar kerucut. `SNELL_TIR 0` (baru, default): tidak ada pantulan total, sky + awan tampil di semua sudut, hanya jalur air antara mata dan permukaan yang menggelapkannya.
   `SNELL_TIR 1` = perilaku lama.
2. Garis pemotong di horizon: (a) `window` baru aktif untuk `viewDir.y > 0.03`, jadi pita 1.7 derajat di atas horizon jatuh ke jalur fog biasa; (b) jalur air untuk sinar tepat di atas horizon = (kedalaman pemain) / sin(sudut),
   hanya beberapa blok bila pemain dekat permukaan = udara bersih, sedangkan sinar tepat di bawah horizon penuh fog. Garis itu bergerak mengikuti mata pemain.
   Sekarang `window` untuk `viewDir.y > 0`, dan jalur air sinar yang menyerempet permukaan tumbuh menuju horizon: `UW_HORIZON_PATH` 40 blok yang memudar sampai `UW_HORIZON_BAND` 0.25 (sekitar 14 derajat).
   Berlaku untuk langit (`tSurf`) dan darat di atas air (`surfDist`, dibatasi jarak piksel).
Tuning: `UW_HORIZON_PATH` lebih besar = horizon lebih teal dan seam hilang lebih lebar; 0 = tanpa penyatuan.
