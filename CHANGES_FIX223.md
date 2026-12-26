# fix 223 (belum di-compile ulang, belum diuji di game): perbaikan error build fix 222
- Error (Android, DeferredIndirectSpecular): `deferred_indirect_specular.glsl:228 'puddleK' : undeclared identifier` dan `:231 'puddleK' : redefinition`.
- Penyebab: sisa fix 164 di blok awal main memakai `puddleK` dan `gWetFilm` SEBELUM `float puddleK` dideklarasikan (deklarasinya baru di fix 220, di bawahnya).
  Sejak fix 220 basah ditulis di prepass, jadi `gWetFilm` tidak pernah terisi di pass ini (selalu 0): baris itu tidak berefek apa pun selain error.
- Perbaikan: baris sisa itu dan dua komentar fix 159 / 164 di atasnya dihapus. Perilaku tidak berubah.
- Catatan: `filmK = gWetFilm * (1.0 - metalness)` (sekitar baris 351) juga selalu 0 di pass ini sejak fix 220 (kode mati, tapi sah untuk compiler). Lapisan basah di pass ini
  belum punya F0 sendiri; kalau mau, bisa diturunkan dari roughness G-buffer seperti `puddleK`.
