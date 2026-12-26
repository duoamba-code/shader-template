# Fix 239 (belum dikompilasi, belum diuji di game)
- Bayangan cascade: penumbra berdasarkan jarak peneduh (PCSS hemat). Setelan SHADOW_SOFTNESS / SEARCH_BLOCKS / MAX_BLUR_TEXELS di lib/shadow.glsl.
- Biaya: 3 gather di terang / bayangan penuh, 7 di penumbra (dulu selalu 4). Bayangan orang pertama tidak diubah.
