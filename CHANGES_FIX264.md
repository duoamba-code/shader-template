# fix 264
- Ground fog: lapisan gumpal + lapisan rata, kepadatan per pagi / siang / sore / malam, tambahan hujan, erosi tepi (cara Bliss, ditulis sendiri).
- Bayangan awan pada ground fog.
- Froxel (PopulateVolume): cahaya matahari dikalikan bayangan awan, dihitung di sudut workgroup.
- Kepadatan dan bayangan awan dipindah ke lib/cloud_density.glsl. Belum dikompilasi.
