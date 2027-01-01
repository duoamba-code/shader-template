# Fix 275: bidang sampel RSM tidak lagi mengikuti kamera

- Tingkat bidang sampel ditentukan posisi permukaan di dunia (kelipatan 8 blok, dibaurkan), bukan posisi kamera.
- Belum terbukti menghilangkan gejala "RSM hilang saat naik": uji Mesa tidak mereproduksinya.
- Keterbatasan yang tersisa: sampel titik jarang (celah cahaya kecil bisa terlewat), tanpa oklusi.
