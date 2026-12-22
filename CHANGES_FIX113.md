# Fix 113 (di atas fix 112)

Belum dikompilasi. Tidak ada kode debug.

## Cermin permukaan dari bawah masih lebih gelap daripada air di sekitarnya
1. Sinar volumetrik hilang di zona cermin. Pass akhir menaruh kabut dan sinar di SETIAP piksel bawah air, tetapi `DeferredWater` lalu mengalikan frame dengan (1 - alpha) (alpha ~ 1 di zona pantulan total),
   jadi di cermin sinar itu terhapus sementara terrain / air di sampingnya tetap bersinar. Sekarang pass air mengembalikan bagian yang diambil: `sinar * alpha` (total = sinar satu kali, bukan dua).
2. Riak gelombang (0.6 .. 1.8) mengalikan warna medium polos juga, menjadi garis gelap sepanjang cermin. Sekarang riak penuh hanya pada pantulan SSR; pada medium `UW_RIPPLE_FOG` 0.35.
