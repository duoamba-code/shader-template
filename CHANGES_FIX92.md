# Fix 92: air, underwater dan refleksi air = Mirai, sepenuhnya

Belum dikompilasi. Sakelar: `WATER_MIRAI_EXACT` di `lib/common.glsl` (1 = Mirai, 0 = pipeline fix 91 yang masih utuh di file).

## Pass akhir (`deferred_mixed_resolution.glsl`, cabang di awal `main`, hanya Overworld)
Persis `SURFACE_RADIANCE_UPSCALE_PASS` Mirai:
- `isWaterbody` = `SpecularLighting.r < 1` (mask pass kaustik), `isUndewater` = kamera di bawah air, `isTerrain` = `depth < 1`.
- Terrain = `DiffuseLighting`, langit = atmosfer (`calcOpenSkyColor`, tidak pernah warna fog air), awan di atasnya.
- `isWaterbody && isUndewater`: `warna * exp(-(0.85,0.28,0.2) * jarak) + (0.000203,0.06081,0.135335) * luminance(absorb) * CameraLightIntensity.y * 0.01`.
- `!isWaterbody`: fog udara (dipaksa mode udara walau kamera di bawah air).
- Sinar volumetrik hanya bila `!isWaterbody ^^ isUndewater`.
- Tidak ada: WaterDepth, refraksi, jendela Snell, perkiraan tinggi permukaan, mirror buatan pass akhir, klasifikasi udara/air sendiri.
- Tetap ada (di luar deteksi): caustic Gerstner, hanya pada terrain yang berada di mask air (di Mirai: `calcCaustic` pada piksel `waterBodyMask < 1`).

## Pass air (`deferred_water.glsl`)
Persis `WATER_SURFACE_PASS` Mirai: kilau matahari (F0 0.02), fog udara + awan, alpha 0.5; dari bawah alpha = `smoothstep(1, 0, dot(n, refract(d, -n, 1.333)) * exp(-jarak * 0.15))`. Tidak di-premultiply.

## Indirect specular (`deferred_indirect_specular.glsl`)
Permukaan air dipantulkan di sini seperti Mirai: SSR + sky probe dari atas, SSR saja dari bawah. `ssr = texture(s_SSRTexture, uv)` langsung, tanpa upsample, tanpa boost 1.6.
Satu pengecualian: ambang bawah air tetap `FogAndDistanceControl.r < 0.05` (Mirai 1e-4), karena pass ini tidak punya uniform `CameraIsUnderwater`.

## Ke Mirai di tempat lain
`isUndewater` di pass akhir memakai `isUnderwaterFog()` (uniform `CameraIsUnderwater`), bukan `FogAndDistanceControl.r < EPS_4` seperti Mirai, karena pengukuran di perangkat ini.
