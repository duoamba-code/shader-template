# Fix 116 (di atas fix 115, belum dikompilasi): SSR air tidak kedut-kedut, awan tidak menimpa SSR

## 1. Refleksi kedut-kedut (`screen_space_reflection.glsl`)
Fix 112 mematikan temporal (`SSR_TEMPORAL_ENABLED 0`): hasilnya mentah per frame. Keputusan kena / tidak kena tiap piksel berubah mengikuti jitter sub-piksel kamera
(kedalaman yang dibaca bergeser tiap frame), terutama di tepi tipis (batang pohon, tepi pantai) -> pantulan berdenyut.
- `SSR_TEMPORAL_ENABLED 1`, tetapi bobot frame baru mengikuti gerakan: diam `SSR_TEMPORAL_NEW` 0.28 (banyak history, history di-clamp ke tetangga = tidak ada ghost),
  bergerak `SSR_TEMPORAL_NEW_MOVING` 0.80 (hampir mentah = tidak ada smear). "Bergerak" diukur dari geseran reproyeksi (mulai 1 px, penuh di `SSR_TEMPORAL_MOVE_PX` 3 px).
- Histeresis: piksel yang kehilangan hit mempertahankan `SSR_NOHIT_KEEP` 0.6 dari pantulan sebelumnya (menghilang dalam beberapa frame, tidak langsung mati).
Kalau masih berdenyut saat diam: turunkan `SSR_TEMPORAL_NEW` (0.18). Kalau ada ekor saat bergerak: naikkan `SSR_TEMPORAL_NEW_MOVING` atau turunkan `SSR_TEMPORAL_MOVE_PX`.

## 2. Awan menimpa SSR (`deferred_water.glsl`)
Urutan pass: DeferredWater -> SSR -> DeferredIndirectSpecular (additif). Pass air menambahkan lapisan awan ke frame tanpa tahu di mana SSR akan kena, jadi awan beige dilukis
di atas pantulan pohon. Sekarang `WATER_CLOUD_SSR_MASK 1`: pass air menjalankan march pendek (40 langkah, `lib/ssr.glsl` kini bisa menimpa `SSR_STEPS` / `SSR_REFINE_STEPS`)
dengan pertanyaan yang sama dan mengalikan bobot awan dengan `1 - kena`. Di tempat sinar pantul kena benda, tidak ada awan.
