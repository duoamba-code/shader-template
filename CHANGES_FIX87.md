# Fix 87 — langkah 1: gelombang + caustic dari Mirai (belum dikompilasi)

Berdasarkan shader-water-fix86 (__1_). Langkah berikutnya (belum dikerjakan): 2) fog air / underwater, 3) refleksi air (SSR cara Mirai + alpha Mirai).

## File baru
- `lib/water_wave.glsl`: rumus Mirai (https://www.shadertoy.com/view/MdXyzX): `waves1` (normal), `waves2` + `calcCaustic` (caustic), `calcWaterNormal`.
  Tambahan satu-satunya: parameter oktaf (`calcCausticN`) agar ray march sinar air bisa memakai 3 oktaf; 10 = Mirai.
- `materials/DeferredMixedResolutionLightingPrepass/uniforms/Time.json`: pass lighting butuh `Time` (seperti Mirai); json vanilla pass itu tidak punya.

## Gelombang (water_prepass.glsl)
- Vertex mengeluarkan `v_tangent` / `v_bitangent` (location 2, 3), fragment membangun TBN.
- `waterNormal = tbn * calcWaterNormal(posisiAbsolut, Time.x, d)`, `d = exp(-jarak * 0.025) * 0.05` (jauh = lebih halus). Posisi absolut = `worldPos.xz - WorldOrigin.xz`.
- Tidak ada riak hujan (Mirai punya; belum diminta).

## Caustic (deferred_mixed_resolution.glsl, lighting prepass)
- Di dalam badan air (`waterBodyMask < 1`) cahaya LANGSUNG dikalikan `calcCaustic(...) * PI`: kamera di dalam air (`FogAndDistanceControl.r < EPS_4`) `+ 0.1`, dari luar `+ 1.0`. Persis Mirai.
- Pass akhir tidak lagi mengalikan warna terang dengan caustic (`waterApplyCaustic` dihapus); ambient tidak ikut kena caustic.
- Sinar air (`waterRays`) memakai pola caustic yang sama (3 oktaf) dan jam `Time.x`.

## Catatan
- Satu jam untuk semuanya: `Time.x` (bukan `waterTime()`), supaya gelombang dan caustic berjalan bersamaan.
- Biaya: normal gelombang = 3 x 10 oktaf per piksel air; caustic = 10 oktaf per piksel di badan air.
- Orientasi normal gelombang bergantung pada tangent mesh air (sama seperti Mirai). Kalau gelombang tampak miring ke arah salah, cek `v_tangent`.

## Fix 88 — cek bahwa perubahan terpakai
- `WATER_WAVE_DEBUG 1` (deferred_water.glsl): permukaan air digambar dengan warna normal gelombangnya. Gelombang baru TIDAK terlihat di mode biasa karena pass air
  belum punya konsumen normal itu dari atas (refleksi dan glint dihapus di fix 83; dikembalikan di langkah 3). Satu-satunya pemakai sekarang: jendela Snell dari bawah air.
- `CAUSTIC_DEBUG 1` (lighting prepass): cahaya langsung di badan air diganti pola caustic. Pola ini sama dengan sebelumnya (kode lama sudah memakai fungsi Mirai);
  yang berubah adalah tempat dan cara pemakaiannya (cahaya langsung saja, `+0.1` di dalam air / `+1.0` dari luar).
- Sinar air kembali memakai `waterTime()` (jam yang sudah terbukti jalan di pass itu); gelombang dan caustic permukaan tetap `Time.x` seperti Mirai.
