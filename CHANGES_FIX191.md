# Fix 191 (belum dikompilasi, belum diuji di game)
- Bug fix 189: penolakan tumbukan SSR dekat kamera memakai kedalaman ternormalisasi (0..1), bukan blok, sehingga hampir semua tumbukan SSR ditolak. Dihapus.
- Kilau matahari di air: mask trace (fix 190) dihapus; dibatasi shadow map + awan saja, seperti Mirai.
