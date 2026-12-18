# Fix 37 (build uji, di atas fix36)
Screenshot: tanaman yang disorot kotak seleksi tidak tergambar sama sekali (bukan hanya gelap), jadi fix36 (pencahayaan) bukan penyebabnya.
- `renderchunk_prepass.glsl`: di pass alpha test, albedo kembali memakai `texture()` seperti Mirai asli (`textureGrad` hanya dipakai bila POM aktif).
- `PLANT_DEBUG 1` (default di build uji ini): piksel alpha test yang biasanya di-discard dicat MAGENTA. Setelah uji, ubah ke 0.
- Belum dikompilasi / belum diuji di game.
