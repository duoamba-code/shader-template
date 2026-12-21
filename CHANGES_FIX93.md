# Fix 93 (di atas fix 92)

Belum dikompilasi (tidak ada Lazurite / Albite di sandbox).

## 1. Error build `DeferredWater`: "vertex shader writes v_scatterColor, fragment unused"
Di cabang `WATER_MIRAI_EXACT` pass air tidak lagi memakai `v_scatterColor`, dan pemakaian sisanya (tint cabang non-Overworld) tidak memengaruhi keluaran, jadi compiler membuangnya dan link gagal.
Varying itu dihapus dari vertex dan fragment (lokasi: absorb 0, texcoord 1, projPos 2). Tint cabang non-Overworld sekarang `luminance(v_absorbColor * 0.2)` (tanpa suku scatter).

## 2. Deteksi / pembacaan SSR seperti original (`deferred_indirect_specular.glsl`)
Original (`DoIndirectSpecularShading`, unpack) tidak punya kasus khusus air / bawah air: SSR + probe untuk SEMUA piksel G-buffer, SSR dibaca di `uv * ViewportScale.xy`, bobot `ssr.w * SSRParameters.y`.
- SSR dibaca `texture(s_SSRTexture, uv * ViewportScale.xy)` (fix 92 membacanya tanpa `ViewportScale`, seperti Mirai: pada viewport berskala buffer terbaca di tempat yang salah, SSR hanya muncul di sebagian layar).
- Alur air khusus (`INDIRECT_SPEC_WATER`, `INDIRECT_WATER_SSR_BOOST`) dibuang: permukaan air memakai `indirectSpecular` seperti piksel lain. Dari bawah air tetap SSR saja (tanpa probe langit).

## 3. Alpha tidak bentrok (`WATER_ALPHA_COMP 1`, lib/common.glsl)
Pass akhir asli menambahkan `SpecularLighting` ke warna scene, lalu pass air menimpanya dengan alpha (0.5 dari atas, sampai 1 dari bawah): SSR di air dikalikan (1 - alpha), jadi dua alpha saling meredam.
Sekarang `DeferredIndirectSpecular` menulis pantulan air dibagi (1 - alpha pass air), dengan rumus dan piksel yang sama (`WATER_ABOVE_ALPHA` 0.5; dari bawah `smoothstep(1, 0, dot(n, refract(d, -n, 1.333)) * exp(-jarak * 0.15))`).
Alpha dari bawah dibatasi `WATER_UW_ALPHA_MAX` 0.9 (di pass air dan di sini) supaya gain paling besar 10x dan pantulan tetap menembus di zona pantulan total.

## 4. Jendela Snell
Tetap di permukaan, dari alpha pass air (normal G-buffer permukaan, `refract`), bukan efek prosedural di pass akhir: tidak ada kode jendela di cabang Mirai-exact. Tidak diubah.
