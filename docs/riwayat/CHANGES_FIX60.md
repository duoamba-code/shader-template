# Fix 60: SSR = algoritma ORIGINAL (dari shader game), bukan Mirai

Sumber: `unpacked_26_70` (shader vanilla hasil kompilasi). Mirai menyederhanakan banyak hal; beda yang mempengaruhi MUNCUL / TIDAKNYA SSR:

| | Original | Mirai (fix59) |
|---|---|---|
| uv | `a_texcoord0 * ViewportScale.xy` di vertex, ray di ruang layar ber-skala | `ViewportScale` diabaikan |
| baca SSR di IndirectSpecular | `texture(SSRTexture, uv * ViewportScale.xy)` | `uv` polos |
| langkah | `SSRRayMarchingParams.x` langkah maks, `.y` px per langkah | tetap 50 langkah, stride = jarak/50 (loncat jauh) |
| awal ray | digeser `.z` sepanjang normal (tanpa self hit) | tidak digeser |
| hit | binary refine `.w` langkah | dimatikan (dikomentari) |
| ketebalan | `SSRFadingParamsAndThickness.w` | `smoothstep*0.9+0.1` (~1.0 = hampir tak terbatas) |
| confidence | min(tepi layar, ujung ray, arah hit terhadap ray, roughness) | hanya roughness |
| validitas | alpha >= 0 valid, -1 = tak ada hit | alpha < 0 / > 0 dicampur |
| filter temporal | tetangga tanpa hit = hitam, `.x` on/off, `.y` ukuran kotak, `.z` radius, `.w` bobot | tetangga tanpa hit memakai warna terakhir |
| gap fill | vertikal 1 atau 2 piksel | dilewati |
| bobot di IndirectSpecular | `ssr.a * SSRParameters.y`, gerbang `SSRParameters.x != 0` | `ssr.a`, gerbang `.r > 0` |

## File
- `include/screen_space_reflection.glsl`: port 1:1 dari original (RayMarch, FillGaps off/on, GetReflectedColor).
- `include/deferred_indirect_specular.glsl`: baca SSR di `uv * ViewportScale.xy`, bobot `SSRParameters.y` (`INDIRECT_SSR_WEIGHT`), gerbang `!= 0`.
- Belum dikompilasi.
