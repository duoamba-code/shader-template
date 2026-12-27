# Ground fog
- Noise: Worley 3D awan (layer 1 rand.png) menggantikan layer 4; pemampatan Y 2.5x dibuang.
- Noise diratakan bila langkah march panjang (mencegah coretan).
- Panjang jalur dihitung dari titik masuk lapisan (maks 256), tanpa fade bulat 192.
- Tepi dunia melebur ke warna yang sama dengan piksel langit; langit bersih bila kamera di atas lapisan.
