# Fix 273: RSM berubah bentuk saat matahari bergerak

- Kisi sampel dikunci ke sumbu dunia (horizontal; ZY saat matahari rendah), jarak 1 blok, radius 3 tegak lurus cahaya.
- Depth pemantul diinterpolasi bilinear. RSM_STRENGTH 2.5.
- Uji Mesa: perubahan antar sudut matahari turun jauh; masih ada garis halus di kaki dinding saat matahari rendah.
- Biaya naik: kira-kira 30-60 sampel per piksel, dua kali lipat di masa peralihan bidang.
