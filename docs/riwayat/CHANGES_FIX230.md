# Fix 230 (belum dikompilasi, belum diuji di game)
- GI: blur 2 tahap (3x3 di pass warna + 3x3 di indirect), titik terang dibatasi terhadap sekitarnya, history dijepit ke rentang frame ini.
- Sky bounce pindah ke SSPT: hanya bagian hemisfer yang sinarnya tidak kena apa pun. Bounce analitik di ambient.glsl dibuang.
- SSAO dihapus, diganti oklusi bersinar ala SSPT (lib/sspt_ao.glsl) di pass ambient, pola tetap tanpa noise.
- GI STRENGTH 1.5, SATURATION 1.0.
