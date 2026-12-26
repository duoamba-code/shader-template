# Fix 238 (perapian; belum dikompilasi, belum diuji di game)
- Define tak terpakai dihapus (56), lib/ssr_sample.glsl dan ssrSurfaceDepth dihapus.
- ssptSub / preExpMul (nilai tetap) dibuang, pass FillGaps disederhanakan, pomIsGrey -> isGreyTexel.
- Catatan perubahan dipindah ke docs/riwayat. Uniform, buffer, sampler tidak disentuh.
