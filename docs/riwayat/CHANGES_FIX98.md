# Fix 98 (belum dikompilasi): banding SSR
- Uji hit: perpindahan dari depan ke belakang scene, ketebalan diuji setelah binary search (dulu memakai depth piksel yang salah -> garis-garis).
- Stride dibatasi (1.5 px, maks 5x), sampai 192 langkah; jitter tetap per piksel (SSR_JITTER).
- SSR_WATER_WAVE 1.0 (gelombang tidak diredam lagi).
