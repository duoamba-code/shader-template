# Fix 101 (belum dikompilasi): permukaan dari bawah overbright
- Penyebab: DeferredIndirectSpecular membagi hasil dengan (1 - a), padahal pass itu ditambahkan SESUDAH DeferredWater (seperti Mirai).
- Sekarang outColor = mirror * a. UW_ALPHA_CAP 1.0, batas UW_SSR_MAX (fix 99) dihapus.
