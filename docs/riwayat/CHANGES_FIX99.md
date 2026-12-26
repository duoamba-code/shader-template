# Fix 99 (belum dikompilasi): permukaan air overbright dari bawah
- UW_ALPHA_CAP 0.96 -> 0.75 (penguatan a/(1-a) maksimal 3x, dulu 24x).
- Warna hit SSR bawah air dibatasi UW_SSR_MAX (1.2) x luminance fog air.
