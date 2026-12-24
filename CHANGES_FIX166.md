# Fix 166 (belum dikompilasi, belum diuji di game)
- SSR gap fill: koordinat hit beda benda tidak dicampur; vertikal didahulukan (SSR_FILL_SAME).
- SSR temporal: SSR_TEMPORAL_NEW 0.18, SSR_NOHIT_KEEP 0.85, SSR_REJECT_STILL 0.25; bobot engine hanya saat bergerak.
- Shadow: filter minimum 1 texel, margin cascade 0.99, normal muka blok dikunci ke sumbu.
- NaN: pembagi bias bayangan, history SSR, reprojection, pow tepi SSR, fade roughness, unExpose, tonemap, bloom.
