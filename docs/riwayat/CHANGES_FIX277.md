# Fix 277: build DeferredMixedResolutionLightingPrepass

- v_absorbColor tidak lagi dikirim ke pass indirect (RSM sudah pindah ke DirectionalLighting).
- RSM_MAX_DIST 48 -> 128 supaya RSM tidak hilang saat kamera naik.
