# Fix 119: build DeferredIndirectSpecular, caustic entity/partikel, langit sampai luar angkasa

## 1. Error build
`material.json` mengganti SELURUH daftar buffer vanilla. Fix 118 hanya mendaftarkan `CausticsTexture`, jadi `s_*_REG` lain hilang.
Sekarang semua buffer yang dipakai pass-nya didaftarkan (termasuk `SpecularLighting` untuk pass Upscale). `CausticsTexture` pindah ke slot 5 (slot 9 milik SpecularLighting).

## 2. Entity & partikel forward
`lib/forward_caustic.glsl` (baru): `ActorForwardPBR` dan turunannya + `ParticleForwardPBR` membaca `rand.png` dan mendapat caustic saat kamera di dalam air.
Pola utama Gerstner (sama dengan dasar air), distorsi `FORWARD_CAUSTIC_WARP` dari tile normal rand.png. `FORWARD_CAUSTIC 0` = mati.
Entity/partikel opaque tetap dapat caustic dari pass deferred (tidak diubah).

## 3. Luar angkasa (`lib/sky_view.glsl`, port `sky_planet.glsl`)
Sampai Y 320 = permukaan. Di atasnya 1 blok = 100 m (`SPACE_METERS_PER_BLOCK`): 6-10 km transisi (Y ~380-420), ~Y 1100 ke atas sudah angkasa.
Bintang siang hari, horizon melengkung, matahari putih di luar atmosfer. Kabut jarak di pass deferred ikut menipis. `SKY_SPACE 0` = mati.

## Status uji
Dikompilasi dengan GLSL Mesa (bukan albite): semua varian lolos. Harness yang sama memunculkan error asli pada fix 118.
Belum diuji di game (termasuk apakah engine mengikat rand.png di DeferredIndirectSpecular; kalau pantulan langit hitam: `SKY_REFL_ATLAS 0`).
