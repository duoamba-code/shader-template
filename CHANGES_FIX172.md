# Fix 172 (uji kompilasi pustaka saja)
- unpackMetalness: smoothstep(0.02, 0.60), logam sebagian jadi logam penuh (diffuse gelap, pantulan berwarna albedo).
- Permukaan basah yang memantulkan: diffuse turun (WET_METAL_DARK 0.35).
- Air dari atas: dekat lebih gelap (WATER_NEAR_DARK 0.55, 4-48 blok); jauh jadi cermin (WATER_FAR_MIRROR 0.70, 24-160 blok).
