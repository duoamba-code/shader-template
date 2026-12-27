# Fix 251 (belum di-compile dengan albite, belum diuji di game)
- Tambalan fix 250 (s_RippleTexture) digabung.
- GI: filter 3x3 kontinu (belang / tepi bertangga), cadangan di sambungan blok.
- Oren-Nayar: normal muka, kekasaran diratakan, faktor 0.8..1.2.
- Obor: warna sedikit lebih netral, penguat diturunkan, bahu lembut BLOCK_LIGHT_SHOULDER.
- SSR: DeferredIndirectSpecular membaca s_RippleTexture (slot 4) untuk menggeser pantulan di air dan genangan.
