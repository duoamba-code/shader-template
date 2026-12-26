# Fix 227 (belum dikompilasi, belum diuji di game)
- Bercak gelap: SSPT tidak lagi mengurangi gambar (SSPT_AO_STRENGTH 0). SSAO dikembalikan seperti fix 225.
- GI: STRENGTH 1.0 -> 3.5, saturasi 1.5, batas ambient langit diganti batas lembut SSPT_GI_LIMIT.
- Cek GI mentah: SSPT_DEBUG 1.
