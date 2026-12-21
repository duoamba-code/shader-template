# Fix 88 (di atas fix 87)

Belum dikompilasi / dites di game (tidak ada Lazurite di sandbox). `rand.png` sudah di-bake ulang.

## Sampler (pack/textures/rand.png, dibuat oleh tools/bake_water.py)
| layer | isi |
|---|---|
| 0 (sampler 1) | Gerstner baked: RG = slope, B = tinggi (menggantikan 4 normal map lama) |
| 1, 4, 6 | awan (tidak disentuh, tools/bake_clouds.py) |
| 2 (sampler 3) | tile caustic Voronoi N=6 |
| 3 (dulu tak terpakai) | gradien Voronoise (RG) + tinggi (B) untuk gelombang |
| 5 (sampler 6) | tile caustic Voronoi N=3 |
| 7 (sampler 8, dulu kosong) | tile caustic Voronoi N=9 |

## Gelombang (lib/water_waves.glsl)
Kode HTML: g = 0.5(Gerstner A + Gerstner B) * 0.8 + (grad VoronoiseA + 0.6 grad VoronoiseB) * 0.06 * 0.8. Empat tap atlas per normal (sama jumlahnya dengan sebelumnya).
`waveNormalSoft(soft)`: soft = 1 hanya tap Gerstner besar (refraksi / cermin).

## Caustic (lib/water_caustics.glsl), tanpa parallax
`caus()` HTML: a(uv) b(uv*.62+.31) c(uv*1.7-.17), val = a*b*1.8+(a+b+c)*.2, pow 1.5, dispersi RGB 0.005, skala 0.16.
Koordinat = xz dunia absolut: tidak ada proyeksi sepanjang arah matahari ke bidang air (`cauPlane` dihapus). Tile bergeser (scroll HTML) dan sedikit di-warp slope Gerstner.
`waterCausticRGB()` dipakai pass akhir (slope = bend dasar), `waterCaustic()` (1 channel, 3 fetch) dipakai sinar volumetrik.

## Godrays bawah air (lib/volumetric_rays.glsl)
Fase Mie dua lobus: lebar g=0.55 + inti g=0.85 (bobot 0.35, batas 40): menyala saat menghadap matahari, hampir hilang saat membelakangi.
16 langkah shadow (sebelumnya ~9), kontras strand caustic 1.7, kekuatan 0.09. Parameter: VOL_UW_G_WIDE/CORE, VOL_UW_CORE_WEIGHT, VOL_UW_STEPS.

## SSR (screen_space_reflection.glsl)
Akumulasi temporal dibuang total (history, statistik tetangga, clamp). Hasil piksel = fungsi frame ini saja. Anti banding: stride maks 1.5 px, minimal 64 langkah, 10 langkah binary refine.
lib/ssr.glsl (cermin air di pass akhir) memang sudah tanpa jitter (konstan 0.5).
