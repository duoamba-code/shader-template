# Fix 82 (di atas fix 81)

Belum dikompilasi.

## 1. Deteksi air = mask Mirai (`WATER_DETECT_MIRAI 1`, lib/water_common.glsl)
Piksel air ditentukan oleh mask badan air (`SpecularLighting.r < 1`, ditulis pass kaustik tepat di piksel mesh air), seperti Mirai (`isWaterbody`), BUKAN oleh perbandingan dua depth buffer.
`WaterDepth` tinggal memberi POSISI permukaan untuk piksel yang sudah dinyatakan air oleh mask. Perbandingan depth itu yang membalik tepi air saat bergerak (jitter TAA).
Mask dipakai dengan `waterBodyNear` (piksel + 4 tetangga) supaya lubang kecil di tepi mask tidak memotong air; tes jarak dunia (permukaan di depan dasar) memangkas piksel tambahan di tebing.
Pass air: `finalMirrors` juga benar untuk `seaFallback` (permukaan dari mask + sky light), supaya tidak ada dua mirror.

## 2. Fog bawah air lebih tebal
`UW_FOG_DENSITY` 0.05 -> 0.10 (lib/water_medium.glsl): jarak pandang separuhnya, sinar sky miss dan geometri jauh tetap sama warnanya (satu fungsi). Mau lebih tebal / tipis: ubah angka itu.

## 3. SSR di air terlalu tipis
Bobot mirror = Fresnel (F0 0.03, jadi ~3% saat melihat ke bawah), sama untuk langit dan SSR. Bobot SSR sekarang `mix(Fm, max(Fm * WM_SSR_BOOST, WM_SSR_MIN), conf)`:
dengan hit SSR bobotnya naik (x2.0, minimal 0.12 dikali confidence), tanpa hit tetap Fresnel murni. Dekat = lemah, jauh / grazing = penuh, langit tidak menimpa SSR (campuran sudah `mix(langit, SSR, conf)`).
Kalau masih tipis: naikkan `WM_SSR_MIN` / `WM_SSR_BOOST`; kalau terlalu terang dekat kaki: turunkan `WM_SSR_MIN`.
