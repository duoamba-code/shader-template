# fix 219 (belum di-compile, belum diuji di game)
- SSR: emissive dikenali (tidak dibuang filter firefly, obor tipis ditangkap, terang +1.5x).
- SSR: arah dominan GGX + filter kerucut specular. Temporal tidak diubah.
- Indirect specular: split-sum + kompensasi hamburan ganda, hack reflBoost dihapus.
- Diffuse: Oren-Nayar Fujii -> EON (hemat energi).
