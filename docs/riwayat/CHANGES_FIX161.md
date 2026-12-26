# Fix 161

- `src/include/lib/common.glsl` dirapikan: setting yang sering diubah ada di atas, dikelompokkan, dengan penjelasan singkat. Setting air, caustic, awan, hujan, genangan, relief dan exposure dipindah ke sana dari file pass.
- Tidak ada angka yang diubah. Diperiksa dengan preprocessor (560 varian): kode hasil sama, kecuali urutan di actor/particle forward.
