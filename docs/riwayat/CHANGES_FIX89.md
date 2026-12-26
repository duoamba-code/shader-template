# Fix 89 — di atas fix 88 (belum dikompilasi)

## 1. Fog air / underwater = kode fix83
Medium tetap SATU: `lib/water.glsl` (`waterFogColor()`, `waterTransmittance()`, `waterFog()`, Mirai: ext (0.85,0.28,0.20), scatter (0.000203,0.06081,0.135335)).
Tidak ada formula fog lain yang ditambahkan: pass akhir (`waterFog` / `waterFogColor`), `lib/fog.glsl`, pass air (warna + T dari `waterTransmittance`) tetap memakainya.
Catatan: file fix83 asli tidak ada di tangan saya, jadi "kode fix83" = isi `lib/water.glsl` di fix88 (cocok dengan CHANGES_FIX83). Kalau ada selisih yang kamu ingat, sebut nilainya.

## 2. Refleksi air kembali, cara Mirai (`deferred_indirect_specular.glsl`)
- Dari atas: SEMUA permukaan, termasuk permukaan air (G-buffer: albedo 0, roughness 0, normal gelombang dari `water_prepass.glsl`) lewat `indirectSpecular`:
  sky probe + SSR, Fresnel dari BRDF LUT. Gelombang terlihat di pantulan.
- Dari bawah: hanya permukaan air, hanya SSR, `ssr.a * smoothstep(0.8, 0, dot(n, refract(dir, -n, 1.333))) * exp(-jarak * 0.15)` (Mirai).
- Tidak ada refleksi buatan di pass akhir / pass air (tidak ada yang menimpa SSR dengan langit).

## 3. Agar refleksi tidak tertimpa
Pass air menimpa scene dengan `(1 - alpha)`; alpha dari atas naik ke 1 di air dalam dan menghapus refleksi yang sudah ditambahkan indirect specular.
`WATER_ALPHA_MAX 0.65` (deferred_water.glsl): refleksi minimal 35% tersisa. Naikkan ke 1.0 untuk perilaku lama; turunkan kalau pantulan masih tipis (dasar air dalam jadi kurang tertutup fog).
