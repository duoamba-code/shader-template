# Fix 95 (belum dikompilasi): magenta underwater, SSR anti banding

## Magenta
Fix 94 membaca s_SSRTexture di pass DeferredWater. Dugaan kuat: engine tidak mem-bind tekstur itu di sana (terbaca magenta).
Buffer dihapus; cermin SSR bawah air ditulis lagi oleh DeferredIndirectSpecular. UW_MIRROR_ALPHA (0.8, harus sama di dua file):
makin tinggi = dunia di atas air makin tidak tembus di zona pantulan total.

## SSR (screen_space_reflection.glsl)
96 langkah yang selalu mencapai ujung sinar, tanpa jitter; hit palsu ditolak lalu march lanjut; normal gelombang air diredam
(SSR_WATER_WAVE); normal menghadap kamera di bawah air; isi lubang 2 arah (SSR_FILL_RADIUS); blur spasial (SSR_SPATIAL);
temporal lebih kuat (SSR_TEMPORAL_NEW 0.35).
