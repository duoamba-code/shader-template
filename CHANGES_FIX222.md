# fix 222 (belum di-compile, belum diuji di game)
- SSPT (GI warna + oklusi) di pass SSR untuk piksel roughness >= SSPT_ROUGH_MIN (common.glsl). Temporal hanya untuk SSPT.
- SSR_TEMPORAL_ENABLED 0.
- Upsample SSR mengabaikan texel GI.
- Oklusi = pengurangan perkiraan ambient langit di DeferredIndirectSpecular (perlu dicek di game).
