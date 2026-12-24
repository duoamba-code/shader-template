# Fix 183 (belum dikompilasi, belum diuji di game): vol light tetap froxel, pembacaan dipertajam

- Fix 182 dibatalkan: `VOL_USE_FROXEL 1`, `VOL_FALLBACK 0` (temporal dari froxel engine, bukan TAA).
- `froxelSharp()` (deferred_mixed_resolution.glsl): Catmull-Rom di bidang layar + penajaman, `VOL_FROXEL_SHARP 1.5` (0 = seperti sebelumnya). +10 baca volume per piksel udara.
- Di dekat garis air tetap dipakai interpolasi penolak air (fix 181), tanpa penajaman.
- Batas: ketajaman dibatasi ukuran sel grid froxel milik engine; shader tidak bisa menaikkan resolusinya.
