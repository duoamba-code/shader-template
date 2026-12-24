# Fix 170 (uji kompilasi parsial saja; belum build penuh / tes game)
- Kabut hujan: (1 - e^(-0.006 x blok))^2, maks 0.85. FOG_EXT_RAIN 0.0035 -> 0.00025 (sebelumnya ~0.08 per blok, tebal saat transisi dan vol light).
- Terang: horizon 0.62, zenit 0.46, awan hujan ambient 0.95, AE_RAIN_BIAS 0.75, desaturasi 0.18, bentuk awan lebih terlihat.
- Basah: film 0.78, genangan 0.55 (bentuk genangan tidak diubah).
- Riak hujan prosedural (rain_wet.glsl, RAIN_RIPPLE_*), mengikuti genangan / tanah basah.
- Time.json ditambahkan ke DeferredIndirectSpecular.
