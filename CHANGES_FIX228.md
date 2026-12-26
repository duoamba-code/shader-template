# Fix 228 (belum dikompilasi, belum diuji di game): sky bounce
- calcSkyAmbientOverworld menambah pantulan cahaya langit dari tanah (pendekatan analitik, bukan ray trace).
- Setelan di lib/common.glsl: SKY_BOUNCE_STRENGTH, SKY_BOUNCE_TINT, SKY_BOUNCE_FILL.
- Clamp >= 0 dari fix 189 di pass directional dibuang (memotong koreksi bayangan yang negatif); NaN tetap dibersihkan.
