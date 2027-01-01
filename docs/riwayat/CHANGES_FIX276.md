# Fix 276: RSM ditulis ulang (sampel berpola + blur, konsep shader PC)

- DirectionalLighting: 24 sampel per piksel (pola 4x4), berpusat di penerima, radius 7, disimpan di SpecularLighting.gb (lib/rsm_pack.glsl).
- SurfaceRadiance: blur bilateral 4x4 lalu dikali albedo.
- RSM dihapus dari pass indirect. Writer shadow tidak berubah.
- Perlu compile ulang. Anggapan: SpecularLighting berformat 16F (belum diverifikasi di perangkat).
- Tanpa oklusi; piksel di badan air tidak mendapat RSM.
