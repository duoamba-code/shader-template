# Fix 181 (belum dikompilasi, belum diuji di game): kebocoran warna air lewat vol light

Penyebab: pass akhir membaca froxel vol light vanilla dengan interpolasi trilinear. Froxel itu juga berisi hamburan air dan selnya besar, sehingga kolom yang menatap air
ikut tercampur ke tembok / langit di atas garis air (pita dan noda biru lunak).

- `froxelDry()` (deferred_mixed_resolution.glsl): kolom froxel yang pusatnya berada di mask badan air dibuang dari interpolasi, bobot dinormalkan; kalau keempatnya air,
  dipakai kolom kering di atasnya. Tanpa air di sekitar piksel: sampel sama seperti dulu (+4 baca mask).
- `VOL_FROXEL_TINT_GUARD 1.2`: cahaya froxel tidak boleh lebih berwarna dari cahaya matahari (menahan sisa biru dari riwayat temporal froxel). 0 = mati.
- Vol light tidak dihapus.
