# Fix 96 (belum dikompilasi): basis fix 93

Perubahan fix 94 dan fix 95 dibuang. Satu-satunya perubahan dari fix 93: ray march di screen_space_reflection.glsl
(96 langkah sampai ujung sinar, stride maks 2 px, hit palsu ditolak). Resolve, isi lubang, temporal: sama dengan fix 93.
