# Fix 200 (belum dikompilasi, belum diuji di game)
- Bloom: ambang dan kekuatan mengikuti eksposur (lib/exposure.glsl, dipakai juga oleh tonemap).
- Slider Bloom Intensity (BloomParams.x, asumsi) mengatur bloom + flare; 0 = mati.
- Lens flare: bukan salinan layar lagi, lingkaran lembut dari posisi sumber terang.
