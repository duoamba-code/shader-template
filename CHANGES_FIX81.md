# Fix 81 — penyederhanaan: air = pass air penuh, bawah air = permukaan solid dengan lubang Snell

Belum dikompilasi.

## Di atas air / di dalam air (kamera di luar)
- Tidak ada deteksi y: `wdOk` = WaterDepth valid dan permukaan di depan apa yang ada di belakangnya (tanpa syarat arah / tinggi). `WATER_SEA_FALLBACK 0` (bidang laut / tinggi dasar + kedalaman dihapus).
- Pass air menggambar SELURUH permukaan sendiri: `WATER_MIRROR_FINAL 0` (pantulan di pass akhir mati), air terbuka tanpa dasar: terbuka ke langit by definition. SSR mati (`WATER_PASS_SSR 0`).

## Bawah air (kamera di dalam)
- Snell window prosedural di pass akhir DIHAPUS (tSurf, waterline search, haveSurf, tinggi air, estimator, wave plane, window, refraksi).
- Pass akhir: medium per piksel = aturan Mirai. Di badan air (mask, piksel + 4 tetangga) = air (fog air jarak penuh). Bukan badan air = UDARA: scene apa adanya, langit + awan asli, fog udara
  (`g_airOnly` di lib/fog.glsl: `isUnderwaterFog()` false untuk piksel itu). Piksel tanpa geometri: sinar ke atas = langit = udara, sinar ke bawah / datar = air terbuka jauh = medium air.
- Pass air dari bawah: permukaan SOLID (alpha 1, warna = medium / cermin), Snell window = LUBANG di lembaran itu pada piksel permukaan yang sama: `sin2t = IOR^2 (1 - nDotV^2)`, `hole = 1 - smoothstep(0.78, 1, sin2t)`,
  `alpha = mix(1, fresnel, hole)`. Dari normal gelombang piksel itu sendiri, jadi menempel ke permukaan dan ikut gelombang; tanpa tinggi, jarak, atau refraksi.
- Cahaya mata dari `CameraLightIntensity.y` (engine). Shafts: hanya piksel air (Mirai). Kaustik tanpa bidang air saat kamera di bawah air.

## Fog air dari atas: pembatas yang mengikuti player (fix 82)
Sisi kolom air / kolam / air terjun: bagian di atas garis mata bersih, bagian di bawahnya penuh fog. Sebab: jalur fog + opasitas air memakai SELISIH TINGGI (`surfYAbs - y piksel`, dibagi `-ray.y`) dan
tint pusat `WATER_CENTER_TINT` memakai `ray.y`; semuanya nol untuk sinar ke atas dan besar untuk sinar ke bawah, jadi garisnya jatuh di garis mata.
- Jalur air = jarak antara permukaan (WaterDepth) dan yang ada di belakangnya (SceneDepth), seperti `WaterExtinction` Mirai; suku vertikal `pathV` dibuang (suku jarak jauh `pathFar` tetap).
- Kedalaman untuk cahaya / kaustik / opasitas = sky light piksel itu (`waterDepthAt`, minimal `WATER_MIN_DEPTH`), bukan selisih y.
- Bidang kaustik = 0 (pola di piksel itu sendiri); tint pusat berbasis `ray.y` dihapus.
- Refraksi: syarat `pixelRay.y < -0.01` dibuang (refraksi hidup / mati di garis mata = pembatas yang sama).
