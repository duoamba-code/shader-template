# fix 285
- Awan di pantulan air dipindah ke DeferredIndirectSpecular dan dikomposit penuh (sebelumnya hanya bagian yang lebih terang dari langit, jadi hilang saat sore).
- Logam licin (roughness < 0.4) dan genangan sekarang memantulkan awan.
- SSR kasar: SSR_LOBE_SCALE 0.55 -> 0.22, SSR_LOBE_MAX_PX 32 -> 12.
- Bobot SSR logam x1.5 (INDIRECT_SSR_METAL_GAIN).
