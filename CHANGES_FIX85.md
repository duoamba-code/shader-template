# Fix 85 (di atas fix 84)

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## 1. Refleksi SSR di bawah air (`UW_MIRROR_FINAL 1`, lib/water_waves.glsl)
Penyebab: cermin permukaan dari bawah dibuat pass air, yang tidak punya warna scene yang sudah diberi cahaya. `WATER_PASS_SSR` 0 (SSRTexture tidak terikat di pass itu) jadi cermin bawah air
hanya warna medium datar, tanpa SSR sama sekali. `DeferredIndirectSpecular` tidak mengerjakan kasus bawah air.
Sekarang pass akhir (yang punya `s_DiffuseLighting`) membuatnya, seperti `WATER_MIRROR_FINAL` dari atas:
- titik asal = perpotongan NYATA ray dengan permukaan (`WaterDepth` bila ada, selain itu bidang nominal), normal = normal gelombang statis fix 84.
- `traceSSRWater` terhadap `s_SceneDepth`; warna hit = scene yang sudah diberi cahaya, dikalikan `uwSeusDim(kedalaman hit)` lalu `applyWaterFog` sepanjang kamera -> permukaan -> hit. Meleset = warna medium.
- bobot = Fresnel dari bawah (hampir 0 di dalam jendela, 1 di luar sudut kritis), plus riak (`UW_RIPPLE`) seperti pass air dulu.
- pass air memberi alpha 0 untuk piksel yang sama (depth >= 1 dan ray naik) supaya tidak ada dua cermin. Terrain di atas air (pulau) tetap memakai cermin pass air.
`UW_MIRROR_FINAL 0` = cara lama.

## 2. Blur fog air juga di bawah air (`UW_BLUR 1`)
Di atas air scene di bawah permukaan diburamkan makin kabur menurut jalur air (`REFRACT_BLUR`, `refractFetch`). Di bawah air `refrBlur` selalu 0. Sekarang
`blur = REFRACT_BLUR * UW_BLUR_SCALE * (1 - exp(-jarak * UW_BLUR_DENSITY))`, jarak = kamera -> terrain, atau kaki air (kamera -> permukaan) untuk terrain yang dilihat melalui permukaan.
`UW_BLUR_DENSITY` 0.10, `UW_BLUR_SCALE` 1.0 (piksel penuh = 3 px). Refraksi (pembengkokan gambar) tidak disalin: fix 49 sengaja membuangnya di bawah air.
