# Fix 278 (belum di-compile dengan albite, belum diuji di game)
- RSM ungu: buffer menyimpan warna biasa, tidak lagi kode kroma. Build ulang DeferredMixedResolutionLightingPrepass dan DeferredMixedResolutionSurfaceRadiance.
- Pendar matahari di bawah horizon tidak lagi memanjang (SKY_MIE_SQUASH di lib/sky_view.glsl).
