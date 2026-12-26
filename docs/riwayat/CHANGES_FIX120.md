# Fix 120: disamakan dengan Atmosfer_LUT.html (belum dikompilasi)

- Tonemap: Hable + auto exposure + white balance diganti `tone()` HTML (x0.6, ACES Narkowicz, gamma 2.2). `HTML_EXPOSURE` di color_post_processing.glsl.
- Langit `SKY_BRIGHT` 1.0; cakram matahari / bulan seukuran dan seterang HTML.
- Kabut: 4 m per blok (`AERIAL_DIST_SCALE`), lobus Mie g 0.9076; `VOL_CORE_WEIGHT` 0.015 agar glare tidak dobel.
- Cahaya: matahari 10/PI, ambient irradiance/PI, hemisfer 0.9, pita hangat penumbra mati.
- Malam: eksposur 6x milik HTML dikalikan di sumber cahaya bulan / airglow (obor tidak ikut terang).
- Air: turbidity 4, lobus partikel aktif, fog 2x (eksposur air HTML), kedalaman mata 10.
- Dibiarkan (tidak ada di HTML): awan, volumetric light, bayangan, SSR, caustic.
